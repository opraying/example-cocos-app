/// - **Overlay**: builder-values — Pure-MoonBit HTML5 component constructors, fluent element builders, and DOM command helpers (`native + js`).

///|
/// Bounding client rectangle returned by `measure`.
#derive(Eq, Debug)
pub(all) struct Rect {
  x : Double
  y : Double
  width : Double
  height : Double
}

///|
/// Build an HTML-vocabulary Elm-Architecture component (`UiComp`).
pub fn[Props, Model, Msg, R] component(
  name : String,
  init~ : (@Ui.InitCtx[Props, Model, Msg, R]) -> @Ui.UpdateStep[Model, Msg, R],
  update~ : (@Ui.UpdateCtx[Props, Model, Msg, R], Msg) -> @Ui.UpdateStep[
    Model,
    Msg,
    R,
  ],
  view~ : (@Ui.ViewCtx[Props], Model) -> @Ui.ViewNode[Msg, R],
  subscriptions? : (Model, Props) -> Array[@Ui.SubItem[Msg, R]],
  head? : (Model, Props) -> Array[@Ui.HeadEntry],
  head_with_reads? : (Model, Props, @Ui.SharedReads) -> Array[@Ui.HeadEntry],
  queries? : ArrayView[@Ui.CompQuery[Props, Model]],
  shares? : ArrayView[@Ui.SharedBinding[Model, Msg]],
  children? : ArrayView[@Ui.CompChild[Props, Model, Msg, R]],
  props_eq? : (Props, Props) -> Bool,
  model_codec? : @Ui.Codec[Model],
  props_codec? : @Ui.Codec[Props],
) -> @Ui.UiComp[Props, Model, Msg, R] {
  @Ui.UiComp::make(
    name,
    init~,
    update~,
    view~,
    subscriptions?,
    head?,
    head_with_reads?,
    queries?,
    shares?,
    children?,
    props_eq?,
    model_codec?,
    props_codec?,
  )
}

///|
/// Build an event-emitting HTML component (`UiEmitComp`) for parent `ViewCtx::child_on` or `UiEmitComp::bind_child*`.
pub fn[Props, Model, Msg, Ev, R] emit_component(
  name : String,
  init~ : (@Ui.EmitInitCtx[Props, Model, Msg, Ev, R]) -> @Ui.EmitStep[
    Model,
    Msg,
    Ev,
    R,
  ],
  update~ : (@Ui.EmitUpdateCtx[Props, Model, Msg, Ev, R], Msg) -> @Ui.EmitStep[
    Model,
    Msg,
    Ev,
    R,
  ],
  view~ : (@Ui.ViewCtx[Props], Model) -> @Ui.ViewNode[Msg, R],
  subscriptions? : (Model, Props) -> Array[@Ui.SubItem[Msg, R]],
  head? : (Model, Props) -> Array[@Ui.HeadEntry],
  head_with_reads? : (Model, Props, @Ui.SharedReads) -> Array[@Ui.HeadEntry],
  queries? : ArrayView[@Ui.CompQuery[Props, Model]],
  shares? : ArrayView[@Ui.SharedBinding[Model, Msg]],
  children? : ArrayView[@Ui.CompChild[Props, Model, Msg, R]],
  props_eq? : (Props, Props) -> Bool,
  model_codec? : @Ui.Codec[Model],
) -> @Ui.UiEmitComp[Props, Model, Msg, Ev, R] {
  @Ui.UiEmitComp::make(
    name,
    init~,
    update~,
    view~,
    subscriptions?,
    head?,
    head_with_reads?,
    queries?,
    shares?,
    children?,
    props_eq?,
    model_codec?,
  )
}

///|
/// Focus the element referenced by `el_ref` after commit and emit `on_done(found)`.
pub fn[N, Msg, R] focus(
  el_ref : @Ui.ElemRef[N],
  on_done : (Bool) -> Msg,
  prevent_scroll~ : Bool = false,
) -> @Ui.IssuedCmd[Msg, R] {
  @Ui.IssuedCmd::host_effect(
    kind="focus",
    target=el_ref.name(),
    arg=if prevent_scroll { "1" } else { "0" },
    on_done=fn(s) { Some(on_done(s == "true")) },
  )
}

///|
/// Blur the element referenced by `el_ref` after commit and emit `on_done(found)`.
pub fn[N, Msg, R] blur(
  el_ref : @Ui.ElemRef[N],
  on_done : (Bool) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  @Ui.IssuedCmd::host_effect(kind="blur", target=el_ref.name(), on_done=fn(s) {
    Some(on_done(s == "true"))
  })
}

///|
/// Parse a wire-encoded `"x,y,w,h"` bounding rectangle string returned by host effects.
pub fn parse_rect_wire(raw : String) -> Rect? {
  let trimmed = raw.trim().to_owned()
  if trimmed == "" || trimmed == "none" {
    return None
  }
  try {
    match @json.parse("[" + trimmed + "]") {
      Array(
        [Number(x, ..), Number(y, ..), Number(width, ..), Number(height, ..)],
      ) => Some({ x, y, width, height, })
      _ => None
    }
  } catch {
    _ => None
  }
}

///|
/// Measure the bounding `Rect?` of `el_ref` after commit.
pub fn[N, Msg, R] measure(
  el_ref : @Ui.ElemRef[N],
  on_rect : (Rect?) -> Msg,
) -> @Ui.IssuedCmd[Msg, R] {
  @Ui.IssuedCmd::host_effect(kind="measure", target=el_ref.name(), on_done=fn(
    raw,
  ) {
    Some(on_rect(parse_rect_wire(raw)))
  })
}

///|
/// Join non-empty CSS class names separated by a single space.
pub fn join_class_names(names : ArrayView[String]) -> String {
  let out : Array[String] = []
  for raw in names {
    let trimmed = raw.trim().to_owned()
    if trimmed != "" {
      out.push(trimmed)
    }
  }
  out.join(" ")
}

///|
/// Start building a `<div>` element.
pub fn[Props, Msg, R] div(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("div")
}

///|
/// Start building a `<span>` element.
pub fn[Props, Msg, R] span(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("span")
}

///|
/// Start building a `<p>` element.
pub fn[Props, Msg, R] p(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("p")
}

///|
/// Start building a `<main>` element.
pub fn[Props, Msg, R] main_el(
  h : @Ui.ViewCtx[Props],
) -> @Ui.ViewBuilder[Msg, R] {
  h.el("main")
}

///|
/// Start building a `<header>` element.
pub fn[Props, Msg, R] header(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("header")
}

///|
/// Start building a `<footer>` element.
pub fn[Props, Msg, R] footer(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("footer")
}

///|
/// Start building a `<section>` element.
pub fn[Props, Msg, R] section(
  h : @Ui.ViewCtx[Props],
) -> @Ui.ViewBuilder[Msg, R] {
  h.el("section")
}

///|
/// Start building a `<nav>` element.
pub fn[Props, Msg, R] nav(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("nav")
}

///|
/// Start building an `<article>` element.
pub fn[Props, Msg, R] article(
  h : @Ui.ViewCtx[Props],
) -> @Ui.ViewBuilder[Msg, R] {
  h.el("article")
}

///|
/// Start building an `<aside>` element.
pub fn[Props, Msg, R] aside(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("aside")
}

///|
/// Start building an `<h1>` element.
pub fn[Props, Msg, R] h1(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("h1")
}

///|
/// Start building an `<h2>` element.
pub fn[Props, Msg, R] h2(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("h2")
}

///|
/// Start building an `<h3>` element.
pub fn[Props, Msg, R] h3(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("h3")
}

///|
/// Start building a `<ul>` element.
pub fn[Props, Msg, R] ul(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("ul")
}

///|
/// Start building an `<ol>` element.
pub fn[Props, Msg, R] ol(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("ol")
}

///|
/// Start building an `<li>` element.
pub fn[Props, Msg, R] li(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("li")
}

///|
/// Start building an `<a>` element.
pub fn[Props, Msg, R] a(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("a")
}

///|
/// Start building a `<button>` element.
pub fn[Props, Msg, R] button(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("button")
}

///|
/// Start building an `<input>` element.
pub fn[Props, Msg, R] input(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("input")
}

///|
/// Start building a `<textarea>` element.
pub fn[Props, Msg, R] textarea(
  h : @Ui.ViewCtx[Props],
) -> @Ui.ViewBuilder[Msg, R] {
  h.el("textarea")
}

///|
/// Start building a `<select>` element.
pub fn[Props, Msg, R] select(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("select")
}

///|
/// Start building an `<option>` element.
pub fn[Props, Msg, R] option(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("option")
}

///|
/// Start building a `<label>` element.
pub fn[Props, Msg, R] label(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("label")
}

///|
/// Start building a `<form>` element.
pub fn[Props, Msg, R] form(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("form")
}

///|
/// Start building a `<dialog>` element.
pub fn[Props, Msg, R] dialog(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("dialog")
}

///|
/// Start building an `<output>` element.
pub fn[Props, Msg, R] output(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("output")
}

///|
/// Start building a `<table>` element.
pub fn[Props, Msg, R] table(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("table")
}

///|
/// Start building a `<thead>` element.
pub fn[Props, Msg, R] thead(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("thead")
}

///|
/// Start building a `<tbody>` element.
pub fn[Props, Msg, R] tbody(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("tbody")
}

///|
/// Start building a `<tr>` element.
pub fn[Props, Msg, R] tr(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("tr")
}

///|
/// Start building a `<th>` element.
pub fn[Props, Msg, R] th(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("th")
}

///|
/// Start building a `<td>` element.
pub fn[Props, Msg, R] td(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("td")
}

///|
/// Start building a `<code>` element.
pub fn[Props, Msg, R] code(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("code")
}

///|
/// Start building a `<pre>` element.
pub fn[Props, Msg, R] pre(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("pre")
}

///|
/// Start building a `<blockquote>` element.
pub fn[Props, Msg, R] blockquote(
  h : @Ui.ViewCtx[Props],
) -> @Ui.ViewBuilder[Msg, R] {
  h.el("blockquote")
}

///|
/// Start building an `<hr>` void element.
pub fn[Props, Msg, R] hr(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("hr")
}

///|
/// Start building a `<br>` void element.
pub fn[Props, Msg, R] br(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("br")
}

///|
/// Start building an `<img>` void element.
pub fn[Props, Msg, R] img(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("img")
}

///|
/// Start building a `<details>` element.
pub fn[Props, Msg, R] details(
  h : @Ui.ViewCtx[Props],
) -> @Ui.ViewBuilder[Msg, R] {
  h.el("details")
}

///|
/// Start building a `<summary>` element.
pub fn[Props, Msg, R] summary(
  h : @Ui.ViewCtx[Props],
) -> @Ui.ViewBuilder[Msg, R] {
  h.el("summary")
}

///|
/// Start building a `<fieldset>` element.
pub fn[Props, Msg, R] fieldset(
  h : @Ui.ViewCtx[Props],
) -> @Ui.ViewBuilder[Msg, R] {
  h.el("fieldset")
}

///|
/// Start building a `<legend>` element.
pub fn[Props, Msg, R] legend(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("legend")
}

///|
/// Start building an `<svg>` element (created with SVG namespace in `UiDom`).
pub fn[Props, Msg, R] svg(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("svg")
}

///|
/// Start building an `<path>` SVG element.
pub fn[Props, Msg, R] path(h : @Ui.ViewCtx[Props]) -> @Ui.ViewBuilder[Msg, R] {
  h.el("path")
}
