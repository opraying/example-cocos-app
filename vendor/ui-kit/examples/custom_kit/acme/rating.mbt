///|
/// `acme:Rating`: a 0..max star rating (third-party, namespaced, §3.5 rule 4).
pub fn rating_spec() -> @spec.ComponentSpec {
  {
    name: "acme::Rating",
    js_name: "acme:Rating",
    meta: @spec.ComponentMeta::new(role="slider"),
    layer: Core,
    slots: [],
    props: [
      @spec.PropSpec::value("value", ty=Float),
      @spec.PropSpec::value("max", ty=Int),
    ],
    events: [@spec.EventSpec::new("change", payload=Float)],
    actions: [
      @spec.ActionSpec::new("set_value", arg=Float, ret=Float),
      @spec.ActionSpec::new("clear", ret=Float),
    ],
  }
}

///|
/// The component's own action interpreter (agent `set_value` / `clear`).
fn rating_command(
  _tag : String,
  bag : @spec.PropBag,
  action : String,
  arg : String,
) -> Result[@UiKitAuthoring.BagOutcome, @UiKitAuthoring.BagCommandError] {
  let max_v = bag.num("max", default=5.0)
  let next = match action {
    "set_value" =>
      match @spec.PropBag::of([("v", Str(arg))]).num_opt("v") {
        Some(v) => v.max(0.0).min(max_v)
        None => return Err(BadCommandArgs("set_value expects a number"))
      }
    "clear" => 0.0
    _ => return Err(UnsupportedCommand("acme:Rating has no action " + action))
  }
  Ok({
    result: next.to_string(),
    patch: [("value", Num(next))],
    events: [("change", [Num(next)])],
  })
}

///|
fn render_rating(
  c : @UiKitAuthoring.BagCtx,
) -> @Ui.ViewNode[@UiKitAuthoring.Silent, @Ui.NoEnv] {
  let value = c.num("value").to_int()
  let max_v = c.num("max", default=5.0).to_int()
  let tid = c.str("testid", default="acme-rating")
  let stars : Array[@Ui.ViewNode[@UiKitAuthoring.Silent, @Ui.NoEnv]] = []
  for i in 1..<=max_v {
    let n = i.to_double()
    stars.push(
      @UiKit.button(
        if i <= value {
          "★"
        } else {
          "☆"
        },
        design=c.design,
        variant="ghost",
        size="sm",
        on_press_cb=fn() { c.commit("value", Num(n), "change", [Num(n)]) },
        testid="\{tid}-star-\{i}",
      ),
    )
  }
  @Ui.ViewBuilder::make("ui:hstack")
  .prop_str("testid", tid)
  .prop_str("class", "flex-row items-center gap-1")
  .children(stars)
}

///|
/// The `acme:Rating` definition (pure value).
pub fn rating_def() -> @UiKitAuthoring.ComponentDef[@UiKitAuthoring.BagProps] {
  @UiKitAuthoring.define_bag_component(
    rating_spec(),
    render_rating,
    command=rating_command,
  )
}

///|
/// The built-in catalog plus `acme:Rating`.
pub fn acme_registry() -> @UiKitAuthoring.ComponentRegistry {
  let reg = @UiKitComponents.catalog_registry()
  match reg.add(rating_def()) {
    Ok(_) => reg
    Err(e) => abort("acme: " + @debug.to_string(e))
  }
}

///|
/// A `KitEnv` over `acme_registry()` with the given skin.
pub fn acme_env(skin : @skin.Skin) -> @UiKitAuthoring.KitEnv {
  @UiKitAuthoring.KitEnv::new(skin, acme_registry(), @spec.AgentRegistry::new())
}

///|
let fallback : Ref[@UiKitAuthoring.RegistryEntry?] = Ref(None)

///|
/// Thin function (the codegen shape): `@acme.rating(h, value=3, ...)`.
pub fn[PProps, Msg, R] rating(
  h : @Ui.ViewCtx[PProps],
  value~ : Double = 0.0,
  max~ : Int32 = 5,
  on_change? : (Double) -> Unit,
  testid~ : String = "acme-rating",
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let entry = match fallback.val {
    Some(e) => e
    None => {
      let e = acme_registry().get("acme:Rating").unwrap()
      fallback.val = Some(e)
      e
    }
  }
  @UiKitAuthoring.mount_bag_named(
    h,
    "acme:Rating",
    entry,
    @UiKitAuthoring.BagProps::new(
      @spec.PropBag::of([
        ("value", Num(value)),
        ("max", Num(max.to_double())),
        ("testid", Str(testid)),
      ]),
      emit=fn(ev, args) {
        match (ev, args, on_change) {
          ("change", [Num(v), ..], Some(f)) => f(v)
          _ => ()
        }
      },
    ),
    key?,
  )
}

///|
/// Example app: a rating next to a built-in badge, under one `KitEnv`.
pub fn acme_app(
  env_ref : @UiKitAuthoring.KitEnvRef,
  value : Ref[Double],
  changes : Ref[Array[Double]],
) -> @Ui.UiComp[Unit, Double, Double, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "AcmeApp",
    init=fn(ctx) { ctx.set(value.val) },
    update=fn(ctx, v) { ctx.set(v) },
    shares=[@UiKitAuthoring.kit_env_share(fn(_ : Double) { Some(env_ref) })],
    view=fn(h, v) {
      h
      .el("ui:vstack")
      .children([
        rating(h, value=v, on_change=fn(x) {
          changes.val.push(x)
          value.val = x
        }),
        @UiKitComponents.badge(
          h,
          label="\{v.to_int()} / 5",
          testid="acme-badge",
        ),
      ])
    },
  )
}
