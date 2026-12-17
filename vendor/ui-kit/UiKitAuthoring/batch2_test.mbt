///|
/// P6a batch 2: `CalendarGrid` / `DatePicker` / `TimeField` /
/// `ColorPicker` / `EmojiPicker` registry entries mount under a bound
/// `KitEnv`; user events and agent `act()` drive the same funnel.

///|
pub struct Batch2Model {
  env_ref : @UiKitAuthoring.KitEnvRef
  date_sig : @Reactive.Signal[@UiKitBehaviors.CalDate]
  pick_sig : @Reactive.Signal[@UiKitBehaviors.CalDate]
  time_sig : @Reactive.Signal[@UiKitBehaviors.TimeOfDay]
  color_sig : @Reactive.Signal[UInt32]
  emoji_sig : @Reactive.Signal[String]
  log : Ref[Array[String]]
}

///|
fn make_batch2_model(env : KitEnv) -> Batch2Model {
  {
    env_ref: @UiKitAuthoring.KitEnvRef::new(env),
    date_sig: @Reactive.Signal::new(@UiKitBehaviors.CalDate::new(2026, 12, 15)),
    pick_sig: @Reactive.Signal::new(@UiKitBehaviors.CalDate::new(2026, 12, 15)),
    time_sig: @Reactive.Signal::new(@UiKitBehaviors.TimeOfDay::new(10, 30)),
    color_sig: @Reactive.Signal::new(0xef4444U),
    emoji_sig: @Reactive.Signal::new(""),
    log: Ref([]),
  }
}

///|
fn make_batch2_comp(
  model : Batch2Model,
) -> @Ui.UiComp[Unit, Batch2Model, Unit, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "Batch2App",
    init=fn(ctx) { ctx.set(model) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    shares=[
      @UiKitAuthoring.kit_env_share(fn(m : Batch2Model) { Some(m.env_ref) }),
    ],
    view=fn(h, model) {
      h
      .el("ui:vstack")
      .children([
        @UiKitAuthoring.calendar_grid(
          h,
          model.date_sig,
          on_change=fn(d) { model.log.val.push("cal:\{d.format_iso()}") },
          id="cal",
        ),
        @UiKitAuthoring.date_picker(
          h,
          model.pick_sig,
          on_change=fn(d) { model.log.val.push("pick:\{d.format_iso()}") },
          id="pick",
        ),
        @UiKitAuthoring.time_field(
          h,
          model.time_sig,
          on_change=fn(t) { model.log.val.push("time:\{t.format_24h()}") },
          id="time",
        ),
        @UiKitAuthoring.color_picker(
          h,
          model.color_sig,
          on_change=fn(_v) { model.log.val.push("color") },
          id="color",
        ),
        @UiKitAuthoring.emoji_picker(
          h,
          selected=model.emoji_sig,
          on_select=fn(g) { model.log.val.push("emoji:\{g}") },
          id="emoji",
        ),
      ])
    },
  )
}

///|
async test "batch2: calendar nav + day select, datepicker open/select closes" {
  let env = builtin_env(@skin.default_skin())
  let model = make_batch2_model(env)
  let root = @UiTesting.mount_test_root(make_batch2_comp(model), ())
  root.settle()
  assert_true(root.html().contains("December 2026"))

  root.fire(@UiTesting.Locator::test_id("cal-next"), "click")
  root.settle()
  assert_true(root.html().contains("January 2027"))
  root.fire(@UiTesting.Locator::test_id("cal-prev"), "click")
  root.settle()
  assert_true(root.html().contains("December 2026"))

  root.fire(@UiTesting.Locator::test_id("cal-day-20"), "click")
  root.settle()
  assert_eq(model.date_sig.peek(), @UiKitBehaviors.CalDate::new(2026, 12, 20))
  assert_true(model.log.val.contains("cal:2026-12-20"))

  // DatePicker: closed -> open shows the panel (its own calendar ids),
  // picking a day closes it and fires on_change.
  assert_false(root.exists(@UiTesting.Locator::test_id("pick-cal-day-18")))
  root.fire(@UiTesting.Locator::test_id("pick"), "click")
  root.settle()
  assert_true(root.exists(@UiTesting.Locator::test_id("pick-cal-day-18")))
  root.fire(@UiTesting.Locator::test_id("pick-cal-day-18"), "click")
  root.settle()
  assert_eq(model.pick_sig.peek(), @UiKitBehaviors.CalDate::new(2026, 12, 18))
  assert_true(model.log.val.contains("pick:2026-12-18"))
  assert_false(root.exists(@UiTesting.Locator::test_id("pick-cal-day-18")))
  root.dispose()
}

///|
async test "batch2: agent actions for calendar/date/time/color/emoji" {
  let env = builtin_env(@skin.default_skin())
  let model = make_batch2_model(env)
  let root = @UiTesting.mount_test_root(make_batch2_comp(model), ())
  root.settle()

  let cal = find_snap(env, "CalendarGrid")
  assert_eq(
    env.agents.act(cal.id, "next_month"),
    Ok(Json::string("2027-01-01")),
  )
  assert_eq(
    env.agents.act(cal.id, "select_day", payload=Json::string("2027-01-09")),
    Ok(Json::string("2027-01-09")),
  )
  assert_eq(model.date_sig.peek(), @UiKitBehaviors.CalDate::new(2027, 1, 9))
  assert_true(
    env.agents.act(cal.id, "select_day", payload=Json::string("nope"))
    is InvalidAction(_),
  )

  let pick = find_snap(env, "DatePicker")
  assert_eq(env.agents.act(pick.id, "open"), Ok(Json::boolean(true)))
  root.settle()
  assert_true(root.exists(@UiTesting.Locator::test_id("pick-cal-day-9")))
  assert_eq(
    env.agents.act(pick.id, "select_day", payload=Json::string("2027-01-03")),
    Ok(Json::string("2027-01-03")),
  )
  root.settle()
  assert_false(root.exists(@UiTesting.Locator::test_id("pick-cal-day-9")))
  assert_true(model.log.val.contains("pick:2027-01-03"))

  let time = find_snap(env, "TimeField")
  assert_eq(
    env.agents.act(time.id, "step_hour", payload=Json::number(2.0)),
    Ok(Json::string("12:30")),
  )
  assert_eq(
    env.agents.act(time.id, "step_minute", payload=Json::number(45.0)),
    Ok(Json::string("13:15")),
  )
  assert_eq(
    env.agents.act(time.id, "set_value", payload=Json::string("09:05")),
    Ok(Json::string("09:05")),
  )
  assert_true(model.log.val.contains("time:09:05"))
  assert_true(
    env.agents.act(time.id, "set_value", payload=Json::string("banana"))
    is InvalidAction(_),
  )

  let color = find_snap(env, "ColorPicker")
  assert_eq(
    env.agents.act(
      color.id,
      "set_value",
      payload=Json::number(0x3b82f6U.to_double()),
    ),
    Ok(Json::number(0x3b82f6U.to_double())),
  )
  assert_eq(model.color_sig.peek(), 0x3b82f6U)

  let emoji = find_snap(env, "EmojiPicker")
  assert_eq(
    env.agents.act(emoji.id, "select", payload=Json::string("🚀")),
    Ok(Json::string("🚀")),
  )
  root.settle()
  assert_eq(model.emoji_sig.peek(), "🚀")
  assert_true(model.log.val.contains("emoji:🚀"))
  assert_true(
    env.agents.act(emoji.id, "select", payload=Json::string("🦄"))
    is InvalidAction(_),
  )
  assert_eq(
    env.agents.act(emoji.id, "search", payload=Json::string("fire")),
    Ok(Json::boolean(true)),
  )
  root.settle()
  assert_true(root.exists(@UiTesting.Locator::test_id("emoji-item-fire")))
  root.dispose()
}

///|
async test "batch2: time/color/emoji user events" {
  let env = builtin_env(@skin.default_skin())
  let model = make_batch2_model(env)
  let root = @UiTesting.mount_test_root(make_batch2_comp(model), ())
  root.settle()

  root.fire(@UiTesting.Locator::test_id("time-h-inc"), "click")
  root.settle()
  assert_eq(model.time_sig.peek().format_24h(), "11:30")
  root.fire(@UiTesting.Locator::test_id("time-m-dec"), "click")
  root.settle()
  assert_eq(model.time_sig.peek().format_24h(), "11:25")

  root.fire(@UiTesting.Locator::test_id("color-swatch-3"), "click")
  root.settle()
  assert_eq(model.color_sig.peek(), 0x3b82f6U)
  assert_true(model.log.val.contains("color"))

  root.fire(@UiTesting.Locator::test_id("emoji-tab-gestures"), "click")
  root.settle()
  assert_true(root.exists(@UiTesting.Locator::test_id("emoji-item-thumbs-up")))
  root.fire(@UiTesting.Locator::test_id("emoji-item-clap"), "click")
  root.settle()
  assert_eq(model.emoji_sig.peek(), "👏")
  assert_true(model.log.val.contains("emoji:👏"))

  root.fire_value(@UiTesting.Locator::test_id("emoji-search"), "input", "fire")
  root.settle()
  assert_true(root.exists(@UiTesting.Locator::test_id("emoji-item-fire")))
  assert_false(root.exists(@UiTesting.Locator::test_id("emoji-item-clap")))
  root.dispose()
}
