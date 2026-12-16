///|
/// The toggle example's switch on a transparent, tight canvas: the same
/// component, minus the card behind it. Its caption sits below the canvas
/// and is clipped.
fn switch_scene() -> @Motion.Scene {
  let s = @Motion.scene(
    width=112,
    height=68,
    background=@Motion.Color::rgba(0.0, 0.0, 0.0, a=0.0),
  )
  ignore(@MotionExamples.switch_(s, at=(56.0, 34.0)))
  s.build()
}

///|
priv struct Model {
  notifications : Bool
  saves : Int32
  progress : Double
  expanded : Bool
  active_tab : Int32
  show_banner : Bool
  switch_ctl : @MotionWidget.Controller
  badge_ctl : @MotionWidget.Controller
}

///|
priv enum Msg {
  ToggleNotifications
  Save
  ToggleExpand
  SelectTab(Int32)
  ToggleBanner
}

///|
/// Time at which the checkmark badge has drawn its tick; shown instead of the
/// whole animation when Reduce Motion is on.
let badge_rest : Double = 1.2

///|
fn row_title(title : String, subtitle : String) -> @Ui.ViewNode[Msg, @Ui.NoEnv] {
  @UiNative.vstack(spacing=2.0, align=Start, [
    @UiNative.label(title, font_size=14.0, weight=Medium),
    @UiNative.label(subtitle, font_size=12.0, color=Secondary),
  ])
}

///|
fn settings_view(m : Model) -> @Ui.ViewNode[Msg, @Ui.NoEnv] {
  let switch_row = @UiNative.pressable(
    on_press=ToggleNotifications,
    grow=true,
    testid="notifications-row",
    [
      @UiNative.hstack(
        grow=true,
        align=Center,
        padding=@UiNative.Insets::xy(0.0, 6.0),
        [
          row_title("Notifications", "Banners and sounds"),
          @UiNative.spacer(grow=true),
          @UiMotionAppKit.motion_view(
            m.switch_ctl,
            bools=[("switch.on", m.notifications)],
            width=56.0,
            height=34.0,
            testid="notifications-switch",
          ),
        ],
      ),
    ],
  )
  let progress_row = @UiNative.vstack(spacing=8.0, [
    @UiNative.hstack(align=Center, [
      row_title("Backup", "Syncing to iCloud"),
      @UiNative.spacer(grow=true),
      @UiNative.label(
        "\{(m.progress * 100.0).round().to_int()}%",
        font_size=13.0,
        color=Secondary,
        testid="progress-text",
      ),
    ]),
    @UiNative.progress(value=m.progress, testid="backup-progress"),
  ])
  let save_row = @UiNative.hstack(spacing=12.0, align=Center, [
    if m.saves > 0 {
      @UiMotionAppKit.motion_view(
        m.badge_ctl,
        props=@MotionWidget.Props::new(
          autoplay=false,
          loop_=Once,
          rest_at=badge_rest,
        ),
        radius=10.0,
        width=44.0,
        height=44.0,
        testid="save-badge",
      )
    } else {
      @UiNative.spacer(width=44.0, height=44.0)
    },
    @UiNative.label(
      if m.saves > 0 {
        "Saved"
      } else {
        "Unsaved changes"
      },
      font_size=13.0,
      color=Secondary,
      testid="save-status",
    ),
    @UiNative.spacer(grow=true),
    @UiNative.button(
      "Save",
      on_press=Save,
      variant="accent",
      testid="save-button",
    ),
  ])
  let tab_names = ["General", "Motion", "Sync"]
  let tab_spring = @UiNative.anim_spring(stiffness=360.0, damping=28.0)
  let tabs_row = @UiNative.hstack(
    spacing=8.0,
    align=Center,
    [
      for idx, name in tab_names => {
        let i = idx.to_int()
        let is_active = m.active_tab == i
        let pill = if is_active {
          [
            @UiNative.with_matched_geometry(
              @UiNative.box(
                class="bg-blue-500 rounded-md px-2 py-1",
                key="tab-pill-\{i}",
                testid="tab-pill",
                [@UiNative.label(name, font_size=12.0, weight=Medium)],
              ),
              "demo-tab-pill",
              transition=tab_spring,
            ),
          ]
        } else {
          [
            @UiNative.box(
              class="bg-slate-200 rounded-md px-2 py-1",
              key="tab-idle-\{i}",
              [@UiNative.label(name, font_size=12.0, color=Secondary)],
            ),
          ]
        }
        @UiNative.pressable(on_press=SelectTab(i), testid="tab-btn-\{i}", pill)
      }
    ],
  )
  let card_transition = @UiNative.anim_timing(duration_ms=220.0, easing=EaseOut)
  let flip_card = @UiNative.with_motion(
    @UiNative.box(
      class=if m.expanded {
        "bg-blue-500 rounded-xl opacity-100 p-4"
      } else {
        "bg-slate-700 rounded-md opacity-80 p-2"
      },
      on_press=ToggleExpand,
      key="flip-card",
      testid="flip-card",
      [
        @UiNative.vstack(
          spacing=if m.expanded { 10.0 } else { 2.0 },
          height=if m.expanded { 84.0 } else { 40.0 },
          [
            @UiNative.label(
              if m.expanded {
                "Compositor Card (Expanded)"
              } else {
                "Compositor Card (Compact)"
              },
              font_size=13.0,
              weight=Medium,
            ),
            if m.expanded {
              @UiNative.label(
                "FLIP residual + visual channels on Core Animation",
                font_size=11.0,
                color=Secondary,
              )
            } else {
              @UiNative.spacer(height=0.0)
            },
          ],
        ),
      ],
    ),
    card_transition,
    layout=true,
  )
  let presence_children : Array[@Ui.ViewNode[Msg, @Ui.NoEnv]] = []
  if m.show_banner {
    presence_children.push(
      @UiNative.with_presence(
        @UiNative.box(
          class="bg-emerald-600 rounded-lg p-2",
          key="presence-banner",
          testid="presence-banner",
          [
            @UiNative.label(
              "Live presence banner (CA retire lifecycle)",
              font_size=12.0,
              weight=Medium,
            ),
          ],
        ),
        enter=Pop(scale=0.88),
        exit=Fade,
        transition=@UiNative.anim_timing(duration_ms=120.0, easing=EaseOut),
      ),
    )
  }
  let sibling_footer = @UiNative.with_motion(
    @UiNative.box(
      class="bg-slate-100 rounded-md p-2",
      key="sibling-footer",
      testid="sibling-footer",
      [
        @UiNative.label(
          "Sibling footer (FLIP shifts on banner enter/retire)",
          font_size=11.0,
          color=Secondary,
        ),
      ],
    ),
    card_transition,
    layout=true,
  )
  let children : Array[@Ui.ViewNode[Msg, @Ui.NoEnv]] = [
    @UiNative.label("Settings", font_size=22.0, weight=Bold),
    tabs_row,
    flip_card,
    ..presence_children,
    sibling_footer,
    switch_row,
    @UiNative.divider(),
    progress_row,
    @UiNative.divider(),
    save_row,
  ]
  @UiNative.vstack(
    spacing=10.0,
    padding=@UiNative.Insets::all(16.0),
    align=Stretch,
    children,
  )
}

///|
pub fn model_notes(c : @MotionWidget.Controller) -> Unit {
  c.on_state_change((layer, from, to) => {
    println("state \{c.id}: \{layer} \{from} -> \{to}")
  })
  c.on_complete(() => println("complete \{c.id}"))
}

///|
fn settings_app() -> @Ui.UiComp[Unit, Model, Msg, @Ui.NoEnv] {
  @UiNative.component(
    "SettingsDemo",
    init=fn(ctx) {
      let (badge, _) = @MotionExamples.checkmark()
      let m : Model = {
        notifications: false,
        saves: 0,
        progress: 0.35,
        expanded: false,
        active_tab: 0,
        show_banner: false,
        switch_ctl: @MotionWidget.Controller::new(switch_scene()),
        badge_ctl: @MotionWidget.Controller::new(badge),
      }
      model_notes(m.switch_ctl)
      model_notes(m.badge_ctl)
      ctx.set(m)
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        ToggleNotifications =>
          ctx.set({ ..m, notifications: !m.notifications, })
        Save => {
          m.badge_ctl.restart()
          ctx.set({ ..m, saves: m.saves + 1, progress: 1.0, })
        }
        ToggleExpand => ctx.set({ ..m, expanded: !m.expanded, })
        SelectTab(idx) => ctx.set({ ..m, active_tab: idx, })
        ToggleBanner => ctx.set({ ..m, show_banner: !m.show_banner, })
      }
    },
    view=fn(_ctx, m) { settings_view(m) },
  )
}
