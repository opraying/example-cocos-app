///|
priv enum Msg {
  Select(Int32)
  Toggle(Int32)
  Input(String)
}

///|
priv struct Model {
  selected : Int32
  done : Array[Bool]
  filter : String
}

///|
fn row_view(
  h : @Ui.ViewCtx[Int32],
  m : Model,
  i : Int32,
) -> @Ui.ViewNode[Msg, @Ui.NoEnv] {
  let sel = m.selected == i
  @UiHtml.li(h)
  .key("row-\{i}")
  .class_name(if sel { "row selected" } else { "row" })
  .attr("data-index", i.to_string())
  .attr("aria-selected", if sel { "true" } else { "false" })
  .bool_attr("hidden", m.filter.length() > 0 && i % 3 == 0)
  .on_click(Select(i))
  .children([
    @UiHtml.input(h)
    .attr("type", "checkbox")
    .prop_bool("checked", m.done[i])
    .on_checked(fn(_) { Toggle(i) })
    .to_node(),
    @UiHtml.span(h).class_name("label").text_child("Item <\{i}> & \"name\""),
    @UiHtml.button(h)
    .class_name("btn")
    .style("color: red; width: \{i % 50}px")
    .on_click(Select(i + 1))
    .text_child("Select"),
  ])
}

///|
fn list_view(h : @Ui.ViewCtx[Int32], m : Model) -> @Ui.ViewNode[Msg, @Ui.NoEnv] {
  let n = h.props()
  let rows = Array::makei(n, fn(i) { row_view(h, m, i) })
  @UiHtml.div(h)
  .class_name("app")
  .children([
    @UiHtml.h1(h).text_child("Tasks \{m.selected}"),
    @UiHtml.input(h)
    .prop_str("value", m.filter)
    .on_input(fn(s) { Input(s) })
    .to_node(),
    @UiHtml.ul(h).class_name("list").children(rows),
    @UiHtml.p(h).text_child("footer"),
  ])
}

///|
fn list_comp() -> @Ui.UiComp[Int32, Model, Msg, @Ui.NoEnv] {
  @UiHtml.component(
    "list",
    init=fn(ctx) {
      ctx.set({
        selected: -1,
        done: Array::make(ctx.props(), false),
        filter: "",
      })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        Select(i) => ctx.set({ ..m, selected: i, })
        Toggle(i) => {
          let d = m.done.copy()
          d[i] = !d[i]
          ctx.set({ ..m, done: d, })
        }
        Input(s) => ctx.set({ ..m, filter: s, })
      }
    },
    view=list_view,
  )
}

///|
fn md_doc(n : Int32) -> String {
  let sb = StringBuilder()
  for i in 0..<n {
    sb.write_string(
      "# Heading \{i}\n\nSome *emphasis* and **strong** text with `code` and a [link](https://example.com/\{i}) & <tags>.\n\n",
    )
    sb.write_string(
      "- item one\n- item **two**\n- [x] done\n\n> quoted *text* \{i}\n\n",
    )
    sb.write_string("1. first\n2. second\n\n---\n\n")
  }
  sb.to_string()
}

///|
test "bench: view build + text_of (200 rows)" (b : @bench.T) {
  let h = @Ui.ViewCtx::make(200)
  let m = { selected: 3, done: Array::make(200, false), filter: "x", }
  b.bench(name="view_build_text_of", fn() { b.keep(list_view(h, m).text_of()) })
}

///|
test "bench: mount + render + SSR html (200 rows)" (b : @bench.T) {
  let comp = list_comp()
  b.bench(name="mount_render_html", fn() {
    let tree = @Ui.MountedTree::mount(comp, 200, @Ui.RuntimeContext::new())
    b.keep(@UiHtml.render_node_to_html(tree.render()))
    tree.dispose()
  })
}

///|
test "bench: send + re-render + html (200 rows)" (b : @bench.T) {
  let comp = list_comp()
  let tree = @Ui.MountedTree::mount(comp, 200, @Ui.RuntimeContext::new())
  let mut r = 0
  b.bench(name="send_rerender_html", fn() {
    r += 1
    tree.send(Select(r % 200))
    b.keep(@UiHtml.render_node_to_html(tree.render()))
  })
  tree.dispose()
}

///|
test "bench: markdown parse + view (10 sections)" (b : @bench.T) {
  let doc = md_doc(10)
  b.bench(name="markdown", fn() {
    let v : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiHtml.markdown_to_view(doc)
    b.keep(v.text_of())
  })
}

///|
test "bench: virtualizer measured scroll (2000 items)" (b : @bench.T) {
  let props = @Ui.VirtualizerProps::make(
    count=2000,
    item_size=24.0,
    measure=true,
    overscan=5,
  )
  let mut model = @Ui.Virtualizer::init(props)
  let plan = @Ui.Virtualizer::plan(model, props)
  let items = Array::makei(plan.items.length(), fn(k) {
    @Ui.MeasuredItem::make(plan.items[k], 20.0 + (k % 7).to_double())
  })
  model = @Ui.Virtualizer::update(
      model,
      props,
      MeasuredItems(epoch=model.epoch(), width=320.0, items~),
    ).model
  let mut s = 0
  b.bench(name="virtualizer_scroll", fn() {
    s += 1
    let up = @Ui.Virtualizer::update(
      model,
      props,
      ScrolledViewport(
        offset=(s % 100).to_double() * 50.0,
        height=600.0,
        length=48000.0,
        scrolling=true,
      ),
    )
    b.keep(@Ui.Virtualizer::plan(up.model, props).total)
  })
}

///|
test "bench: form validate (30 fields)" (b : @bench.T) {
  let fields = Array::makei(30, fn(i) {
    @Ui.form_field("f\{i}", required="req", rules=[
      @Ui.FormRule::min_length(3),
      @Ui.FormRule::max_length(20),
    ])
  })
  let v = @Ui.FormValidator::make_strings(fields, mode=OnChange)
  let mut st = v.init()
  for i in 0..<30 {
    st = v.change(st, "f\{i}", "value \{i}")
  }
  b.bench(name="form_validate", fn() { b.keep(v.validate(st).is_valid()) })
}

///|
test "bench: escape_html_attr / escape_html_text" (b : @bench.T) {
  let clean = "row selected data-index aria-selected label button"
  let dirty = "Item <42> & \"name\" with some trailing text"
  b.bench(name="escape_html", fn() {
    b.keep(@UiHtml.escape_html_attr(clean))
    b.keep(@UiHtml.escape_html_text(clean))
    b.keep(@UiHtml.escape_html_attr(dirty))
    b.keep(@UiHtml.escape_html_text(dirty))
  })
}
