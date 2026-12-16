///|
/// Web Motion Showcase Studio — 4-scene interactive browser showcase
/// combining Web Animations API (`DomMotion`, Face B) UI transitions with
/// HiDPI Canvas2D vector scenes (`MotionHost`, Face A) shared 1-to-1 with macOS.

///|
priv struct WebTask {
  id : Int32
  title : String
  subtitle : String
  pinned : Bool
}

///|
priv struct WebToast {
  id : Int32
  title : String
  detail : String
}

///|
struct WebStudioModel {
  scene : Int32
  slow_mo : Bool
  insp_a_open : Bool
  insp_b_open : Bool
  accent : Int32
  saves : Int32
  list_filter : Int32
  tasks : Array[WebTask]
  next_task_id : Int32
  sheet_open : Bool
  toasts : Array[WebToast]
  next_toast_id : Int32
  switch_ctl : @MotionWidget.Controller
  badge_ctl : @MotionWidget.Controller
  heart_ctl : @MotionWidget.Controller
  gal_heart_ctl : @MotionWidget.Controller
  weather_ctl : @MotionWidget.Controller
  record_ctl : @MotionWidget.Controller
  hold_ctl : @MotionWidget.Controller
  pin_ctl : @MotionWidget.Controller
  ring_ctl : @MotionWidget.Controller
  ring_progress : Double
}

///|
enum WebStudioMsg {
  SelectScene(Int32)
  ToggleSlowMo
  ToggleInspA
  ToggleInspB
  SetAccent(Int32)
  ToggleStudioNotif
  ToggleHeart
  StudioSave
  SetRingProgress(Double)
  SetListFilter(Int32)
  AddTask
  TogglePinTask(Int32)
  RemoveTask(Int32)
  ToggleSheet
  PushToast
  DismissTopToast
}

///|
fn web_tab_spring() -> @UiNative.AnimTransition {
  @UiNative.anim_spring(stiffness=280.0, damping=28.0)
}

///|
fn web_card_spring() -> @UiNative.AnimTransition {
  @UiNative.anim_spring(stiffness=240.0, damping=26.0)
}

///|
fn web_exit_ease() -> @UiNative.AnimTransition {
  @UiNative.anim_timing(duration_ms=220.0, easing=EaseOut)
}

///|
fn web_accent_card_class(accent : Int32) -> String {
  match accent {
    1 => "bg-indigo-500 border border-indigo-700 rounded-2xl p-4"
    2 => "bg-emerald-600 border border-emerald-800 rounded-xl p-4"
    3 => "bg-amber-500 border border-amber-700 rounded-2xl p-4"
    _ => "bg-blue-500 border border-blue-700 rounded-xl p-4"
  }
}

///|
fn web_accent_name(accent : Int32) -> String {
  match accent {
    1 => "Indigo"
    2 => "Emerald"
    3 => "Amber"
    _ => "Blue"
  }
}

///|
fn web_initial_tasks() -> Array[WebTask] {
  [
    {
      id: 1,
      title: "Refine WAAPI spring keyframes",
      subtitle: "Closed-form Hermite fit · composite=add",
      pinned: true,
    },
    {
      id: 2,
      title: "Verify additive FLIP residuals",
      subtitle: "Zero main-thread rAF stepping",
      pinned: false,
    },
    {
      id: 3,
      title: "Audit retire_node flow locking",
      subtitle: "Siblings reflow while exit fades out",
      pinned: false,
    },
  ]
}

///|
fn web_switch_scene() -> @Motion.Scene {
  let s = @Motion.scene(
    width=112,
    height=68,
    background=@Motion.Color::rgba(0.0, 0.0, 0.0, a=0.0),
  )
  ignore(@MotionExamples.switch_(s, at=(56.0, 34.0)))
  s.build()
}

///|
fn web_save_checkmark_scene() -> @Motion.Scene {
  let s = @Motion.scene(width=200, height=200, background=@Motion.hex(0x101418))
  let green = @Motion.hex(0x30D158)
  let badge = s.group(name="badge", at=(100, 100))
  let ring = s.circle(
    name="ring",
    parent=badge,
    radius=52,
    stroke=green,
    stroke_width=3,
    opacity=0,
  )
  let dot = s.circle(
    name="dot",
    radius=4,
    at=(0, -70),
    fill=Solid(green),
    opacity=0,
  )
  let _burst = s.replicator(
    name="burst",
    parent=badge,
    count=8,
    step_rotation=45,
    delay=0.015,
    color_step=(0, -0.04, 0.05, 0),
    children=[dot],
  )
  let disc = s.circle(
    name="disc",
    parent=badge,
    radius=48,
    scale=0,
    fill=@Motion.linear([(0, @Motion.hex(0x34E07A)), (1, @Motion.hex(0x1FA84A))]),
    shadow=@Motion.shadow(color=green, opacity=0.45, radius=12, y=0),
  )
  let tick = @Motion.Path::new()
    .move_to(-22, 2)
    .line_to(-7, 17)
    .line_to(23, -15)
  let check = s.path(
    tick,
    name="check",
    parent=badge,
    stroke=@Motion.hex(0xFFFFFF),
    stroke_width=9,
    cap=Round,
    join=Round,
    trim=(0, 0),
  )
  let pop_in = disc.scale.to(1, from=0, dur=0.40, ease=OutBack)
  let ripple = @Motion.par([
    ring.scale.to(1.45, from=0.9, dur=0.55, ease=OutCubic),
    ring.opacity.to(0, from=0.8, dur=0.55, ease=Linear),
  ])
  let sparks = @Motion.par([
    dot.scale.to(1, from=0, dur=0.18, ease=Out),
    dot.position.to((0, -84), from=(0, -58), dur=0.43, ease=OutCubic),
    dot.opacity.to(0, from=1, dur=0.43, ease=In),
  ])
  let draw = check.trim_end.to(1, from=0, dur=0.36, ease=InOutCubic)
  s.play(
    @Motion.par([
      pop_in,
      ripple.delay(0.10),
      sparks.delay(0.12),
      draw.delay(0.22),
    ]),
  )
  s.build()
}

///|
fn web_studio_view(
  m : WebStudioModel,
  stats_fn : () -> @UiMotionDom.DomMotionStats,
) -> @Ui.ViewNode[WebStudioMsg, @Ui.NoEnv] {
  let tab_tr = web_tab_spring()
  let card_tr = web_card_spring()
  let exit_tr = web_exit_ease()
  let st = stats_fn()

  // Top navigation bar with underline matched_geometry indicator + Slow-Mo toggle + WAAPI telemetry
  let scene_names = [
    "Controls & Heart", "Dynamic List & FLIP", "Sheets & Toasts", "Vector Gallery",
  ]
  let scene_rate = if m.slow_mo { 0.35 } else { 1.0 }
  let main_tabs = @UiNative.hstack(
    spacing=6.0,
    align=Center,
    [
      for idx, name in scene_names => {
        let i = idx.to_int()
        let is_active = m.scene == i
        let indicator : @Ui.ViewNode[WebStudioMsg, @Ui.NoEnv] = if is_active {
          @UiNative.with_matched_geometry(
            @UiNative.box(
              class="h-[3px] bg-blue-500 rounded-full",
              key="studio-tab-pill-\{i}",
              testid="studio-tab-pill",
              [],
            ),
            "web-studio-main-tab",
            transition=tab_tr,
          )
        } else {
          @UiNative.box(
            class="h-[3px] bg-transparent",
            key="studio-tab-idle-bar-\{i}",
            [],
          )
        }
        @UiNative.pressable(on_press=SelectScene(i), testid="studio-tab-\{i}", [
          @UiNative.box(
            class="flex flex-col items-stretch gap-1 px-3 py-1 rounded-lg hover:bg-slate-100",
            [
              @UiNative.label(
                name,
                font_size=13.0,
                weight=if is_active { Bold } else { Medium },
                class=if is_active { "text-blue-600" } else { "text-slate-600" },
              ),
              indicator,
            ],
          ),
        ])
      }
    ],
  )

  let slow_btn = @UiNative.pressable(
    on_press=ToggleSlowMo,
    testid="studio-slowmo-btn",
    [
      @UiNative.with_motion(
        @UiNative.box(
          class=if m.slow_mo {
            "bg-amber-500 rounded-lg px-3 py-1"
          } else {
            "bg-slate-200 rounded-lg px-3 py-1"
          },
          key="slowmo-chip",
          [
            @UiNative.label(
              if m.slow_mo {
                "Slow-Mo 0.35x ON"
              } else {
                "Slow-Mo (0.35x)"
              },
              font_size=12.0,
              weight=Medium,
            ),
          ],
        ),
        card_tr,
        layout=false,
      ),
    ],
  )

  let telemetry = @UiNative.box(
    class="bg-slate-100 border border-slate-300 rounded-lg px-3 py-1",
    testid="studio-telemetry",
    [
      @UiNative.label(
        "0 main-thread ticks · WAAPI f:\{st.frame_anims} v:\{st.visual_anims} e:\{st.enter_anims} r:\{st.retire_anims}",
        font_size=11.0,
        color=Secondary,
      ),
    ],
  )

  let top_bar = @UiNative.box(
    class="bg-white border border-slate-200 rounded-xl p-3",
    [
      @UiNative.hstack(spacing=10.0, align=Center, [
        main_tabs,
        @UiNative.spacer(grow=true),
        slow_btn,
        telemetry,
      ]),
    ],
  )

  let body : @Ui.ViewNode[WebStudioMsg, @Ui.NoEnv] = match m.scene {
    0 => {
      // Scene 1: Controls & Inspector
      let insp_a_extra : Array[@Ui.ViewNode[WebStudioMsg, @Ui.NoEnv]] = if m.insp_a_open {
        [
          @UiNative.with_presence(
            @UiNative.vstack(
              spacing=6.0,
              key="insp-a-detail",
              testid="insp-a-detail",
              [
                @UiNative.label(
                  "Spring parameters: stiffness=240, damping=26 (critically damped Apple feel)",
                  font_size=12.0,
                  color=Secondary,
                ),
                @UiNative.label(
                  "Lowered to browser WAAPI KeyframeEffect with zero main-thread stepping.",
                  font_size=12.0,
                  color=Secondary,
                ),
              ],
            ),
            enter=Fade,
            exit=Fade,
            transition=exit_tr,
          ),
        ]
      } else {
        []
      }
      let insp_a = @UiNative.pressable(
        on_press=ToggleInspA,
        testid="insp-card-a",
        [
          @UiNative.with_motion(
            @UiNative.box(
              class=if m.insp_a_open {
                "bg-white border border-blue-400 rounded-2xl overflow-hidden p-4 w-full"
              } else {
                "bg-slate-50 border border-slate-200 rounded-2xl overflow-hidden p-4 w-full"
              },
              key="insp-card-a-box",
              [
                @UiNative.vstack(
                  spacing=8.0,
                  align=Stretch,
                  [
                    @UiNative.hstack(align=Center, [
                      @UiNative.label(
                        "Spring Physics Inspector",
                        font_size=14.0,
                        weight=Bold,
                      ),
                      @UiNative.spacer(grow=true),
                      @UiNative.label(
                        "›",
                        font_size=16.0,
                        class=if m.insp_a_open {
                          "text-slate-500 leading-none transition-transform duration-150 rotate-90 shrink-0"
                        } else {
                          "text-slate-400 leading-none transition-transform duration-150 shrink-0"
                        },
                      ),
                    ]),
                    ..insp_a_extra,
                  ],
                ),
              ],
            ),
            card_tr,
            layout=true,
          ),
        ],
      )

      let insp_b_extra : Array[@Ui.ViewNode[WebStudioMsg, @Ui.NoEnv]] = if m.insp_b_open {
        [
          @UiNative.with_presence(
            @UiNative.vstack(
              spacing=6.0,
              key="insp-b-detail",
              testid="insp-b-detail",
              [
                @UiNative.label(
                  "Concurrent additive WAAPI transforms cap cleanly at 2 per (node, property).",
                  font_size=12.0,
                  color=Secondary,
                ),
              ],
            ),
            enter=Fade,
            exit=Fade,
            transition=exit_tr,
          ),
        ]
      } else {
        []
      }
      let insp_b = @UiNative.pressable(
        on_press=ToggleInspB,
        testid="insp-card-b",
        [
          @UiNative.with_motion(
            @UiNative.box(
              class=if m.insp_b_open {
                "bg-white border border-indigo-400 rounded-2xl overflow-hidden p-4 w-full"
              } else {
                "bg-slate-50 border border-slate-200 rounded-2xl overflow-hidden p-4 w-full"
              },
              key="insp-card-b-box",
              [
                @UiNative.vstack(
                  spacing=8.0,
                  align=Stretch,
                  [
                    @UiNative.hstack(align=Center, [
                      @UiNative.label(
                        "Compositor WAAPI & Additive Guard",
                        font_size=14.0,
                        weight=Bold,
                      ),
                      @UiNative.spacer(grow=true),
                      @UiNative.label(
                        "›",
                        font_size=16.0,
                        class=if m.insp_b_open {
                          "text-slate-500 leading-none transition-transform duration-150 rotate-90 shrink-0"
                        } else {
                          "text-slate-400 leading-none transition-transform duration-150 shrink-0"
                        },
                      ),
                    ]),
                    ..insp_b_extra,
                  ],
                ),
              ],
            ),
            card_tr,
            layout=true,
          ),
        ],
      )

      let swatch_classes = [
        "bg-blue-500 rounded-full w-[28px] h-[28px]", "bg-indigo-500 rounded-full w-[28px] h-[28px]",
        "bg-emerald-600 rounded-full w-[28px] h-[28px]", "bg-amber-500 rounded-full w-[28px] h-[28px]",
      ]
      let swatch_nodes : Array[@Ui.ViewNode[WebStudioMsg, @Ui.NoEnv]] = [
        @UiNative.label("Accent:", font_size=12.0, weight=Medium),
      ]
      for idx, cls in swatch_classes {
        let i = idx.to_int()
        swatch_nodes.push(
          @UiNative.pressable(
            on_press=SetAccent(i),
            testid="accent-swatch-\{i}",
            [@UiNative.box(class=cls, [])],
          ),
        )
      }
      swatch_nodes.push(@UiNative.spacer(grow=true))
      swatch_nodes.push(
        @UiNative.label(
          web_accent_name(m.accent),
          font_size=12.0,
          color=Secondary,
        ),
      )
      let swatches = @UiNative.hstack(spacing=10.0, align=Center, swatch_nodes)

      let accent_preview = @UiNative.with_motion(
        @UiNative.box(
          class=web_accent_card_class(m.accent),
          key="accent-preview-card",
          testid="accent-preview-card",
          [
            @UiNative.vstack(spacing=4.0, [
              @UiNative.label(
                "Accent Surface · \{web_accent_name(m.accent)}",
                font_size=14.0,
                weight=Bold,
              ),
              @UiNative.label(
                "BackgroundColor + BorderColor + CornerRadius lowered to WAAPI",
                font_size=12.0,
              ),
            ]),
          ],
        ),
        card_tr,
        layout=true,
      )

      let interactive_panel = @UiNative.box(
        class="bg-white border border-slate-200 rounded-2xl p-4",
        [
          @UiNative.vstack(spacing=12.0, align=Stretch, [
            @UiNative.label(
              "Dual-Surface Vector Scenes",
              font_size=14.0,
              weight=Bold,
            ),
            @UiNative.hstack(align=Center, [
              @UiNative.pressable(
                on_press=ToggleStudioNotif,
                testid="studio-notif-row",
                [
                  @UiNative.vstack(spacing=2.0, align=Start, [
                    @UiNative.label(
                      "Notifications",
                      font_size=13.0,
                      weight=Medium,
                    ),
                    @UiNative.label(
                      "Press & stretch · spring toggle",
                      font_size=11.0,
                      color=Secondary,
                    ),
                  ]),
                ],
              ),
              @UiNative.spacer(grow=true),
              @UiMotionDom.motion_view(
                m.switch_ctl,
                props=@MotionWidget.Props::new(rate=scene_rate),
                width=56.0,
                height=34.0,
                testid="studio-switch",
              ),
            ]),
            @UiNative.divider(),
            @UiNative.hstack(spacing=12.0, align=Center, [
              @UiMotionDom.motion_view(
                m.heart_ctl,
                props=@MotionWidget.Props::new(rate=scene_rate),
                radius=14.0,
                width=128.0,
                height=128.0,
                testid="studio-heart",
              ),
              @UiNative.vstack(spacing=6.0, grow=true, align=Start, [
                @UiNative.label("Heart Reaction", font_size=13.0, weight=Bold),
                @UiNative.label(
                  "Squash · 16 bursts · odometer",
                  font_size=11.0,
                  color=Secondary,
                ),
                @UiNative.button(
                  "Toggle Heart ♥",
                  on_press=ToggleHeart,
                  variant="accent",
                  testid="studio-heart-btn",
                ),
              ]),
            ]),
            @UiNative.divider(),
            @UiNative.hstack(spacing=10.0, align=Center, [
              if m.saves > 0 {
                @UiMotionDom.motion_view(
                  m.badge_ctl,
                  props=@MotionWidget.Props::new(
                    autoplay=true,
                    loop_=Once,
                    rest_at=0.65,
                    rate=scene_rate,
                  ),
                  restart=m.saves,
                  radius=10.0,
                  width=44.0,
                  height=44.0,
                  testid="studio-badge",
                )
              } else {
                @UiNative.spacer(width=44.0, height=44.0)
              },
              @UiNative.label(
                if m.saves > 0 {
                  "Saved (\{m.saves})"
                } else {
                  "Ready to save"
                },
                font_size=12.0,
                color=Secondary,
              ),
              @UiNative.spacer(grow=true),
              @UiNative.button(
                "Save",
                on_press=StudioSave,
                variant="accent",
                testid="studio-save-btn",
              ),
            ]),
            @UiNative.divider(),
            @UiNative.label(
              "WAAPI · FLIP \{st.frame_anims} · Vis \{st.visual_anims} · In \{st.enter_anims} · Out \{st.retire_anims}" +
              (if m.slow_mo { " · 0.35x" } else { " · 1.0x" }),
              font_size=11.0,
              color=Secondary,
            ),
          ]),
        ],
      )

      @UiNative.hstack(spacing=16.0, align=Start, [
        @UiNative.vstack(spacing=12.0, grow=true, align=Stretch, [
          insp_a, insp_b, swatches, accent_preview,
        ]),
        @UiNative.vstack(width=340.0, spacing=12.0, align=Stretch, [
          interactive_panel,
        ]),
      ])
    }
    1 => {
      // Scene 2: Dynamic List & FLIP
      let filter_names = ["All", "Active", "Pinned"]
      let seg_nodes : Array[@Ui.ViewNode[WebStudioMsg, @Ui.NoEnv]] = []
      for idx, fname in filter_names {
        let i = idx.to_int()
        let active = m.list_filter == i
        let indicator : @Ui.ViewNode[WebStudioMsg, @Ui.NoEnv] = if active {
          @UiNative.with_matched_geometry(
            @UiNative.box(
              class="h-[3px] bg-indigo-500 rounded-full",
              key="list-filter-pill-\{i}",
              testid="list-filter-pill",
              [],
            ),
            "web-studio-list-filter",
            transition=tab_tr,
          )
        } else {
          @UiNative.box(
            class="h-[3px] bg-transparent",
            key="list-filter-idle-bar-\{i}",
            [],
          )
        }
        seg_nodes.push(
          @UiNative.pressable(
            on_press=SetListFilter(i),
            testid="list-filter-\{i}",
            [
              @UiNative.box(
                class="flex flex-col items-stretch gap-1 px-2.5 py-1 rounded-md hover:bg-slate-200/70",
                [
                  @UiNative.label(
                    fname,
                    font_size=12.0,
                    weight=if active { Bold } else { Medium },
                    class=if active {
                      "text-indigo-600"
                    } else {
                      "text-slate-600"
                    },
                  ),
                  indicator,
                ],
              ),
            ],
          ),
        )
      }
      let filter_bar = @UiNative.hstack(spacing=6.0, align=Center, [
        @UiNative.hstack(spacing=4.0, align=Center, seg_nodes),
        @UiNative.spacer(grow=true),
        @UiNative.button(
          "+ Add Task",
          on_press=AddTask,
          variant="accent",
          testid="studio-add-task",
        ),
      ])

      let visible_tasks = m.tasks.filter(fn(t) {
        match m.list_filter {
          1 => !t.pinned
          2 => t.pinned
          _ => true
        }
      })

      let task_nodes : Array[@Ui.ViewNode[WebStudioMsg, @Ui.NoEnv]] = []
      for t in visible_tasks {
        let tid = t.id
        task_nodes.push(
          @UiNative.with_presence(
            @UiNative.with_motion(
              @UiNative.box(
                class=if t.pinned {
                  "bg-white border border-blue-400 rounded-xl p-3"
                } else {
                  "bg-white border border-slate-200 rounded-xl p-3"
                },
                key="studio-task-\{tid}",
                testid="studio-task-\{tid}",
                [
                  @UiNative.hstack(spacing=10.0, align=Center, [
                    @UiNative.vstack(spacing=2.0, align=Start, [
                      @UiNative.label(t.title, font_size=13.0, weight=Medium),
                      @UiNative.label(
                        t.subtitle,
                        font_size=11.0,
                        color=Secondary,
                      ),
                    ]),
                    @UiNative.spacer(grow=true),
                    @UiNative.button(
                      if t.pinned {
                        "Unpin"
                      } else {
                        "Pin"
                      },
                      on_press=TogglePinTask(tid),
                      testid="studio-pin-\{tid}",
                    ),
                    @UiNative.button(
                      "Done",
                      on_press=RemoveTask(tid),
                      testid="studio-remove-\{tid}",
                    ),
                  ]),
                ],
              ),
              card_tr,
              layout=true,
            ),
            enter=Pop(scale=0.94),
            exit=Fade,
            transition=exit_tr,
          ),
        )
      }

      @UiNative.vstack(spacing=12.0, align=Stretch, [
        filter_bar,
        @UiNative.vstack(spacing=10.0, align=Stretch, task_nodes),
      ])
    }
    2 => {
      // Scene 3: Sheets & Toasts
      let controls = @UiNative.hstack(spacing=10.0, align=Center, [
        @UiNative.button(
          if m.sheet_open {
            "Close Inspector Sheet"
          } else {
            "Open Inspector Sheet"
          },
          on_press=ToggleSheet,
          variant="accent",
          testid="studio-sheet-btn",
        ),
        @UiNative.button(
          "Push Toast",
          on_press=PushToast,
          testid="studio-push-toast",
        ),
        @UiNative.button(
          "Dismiss Top",
          on_press=DismissTopToast,
          testid="studio-dismiss-toast",
        ),
        @UiNative.spacer(grow=true),
        @UiNative.label(
          "Active toasts: \{m.toasts.length()}",
          font_size=12.0,
          color=Secondary,
        ),
      ])

      let sheet_area : Array[@Ui.ViewNode[WebStudioMsg, @Ui.NoEnv]] = []
      if m.sheet_open {
        sheet_area.push(
          @UiNative.with_presence(
            @UiNative.box(
              class="bg-slate-800 bg-opacity-10 rounded-2xl p-4",
              key="studio-sheet-backdrop",
              testid="studio-sheet-backdrop",
              [
                @UiNative.with_presence(
                  @UiNative.box(
                    class="bg-white border border-slate-300 rounded-2xl p-5",
                    key="studio-sheet-card",
                    testid="studio-sheet-card",
                    [
                      @UiNative.vstack(spacing=8.0, align=Stretch, [
                        @UiNative.hstack(align=Center, [
                          @UiNative.label(
                            "Web Inspector Sheet",
                            font_size=16.0,
                            weight=Bold,
                          ),
                          @UiNative.spacer(grow=true),
                          @UiNative.button(
                            "Close",
                            on_press=ToggleSheet,
                            testid="studio-sheet-close",
                          ),
                        ]),
                        @UiNative.label(
                          "Spring Grow(scale=0.94) + Fade enter, delayed WAAPI retire on dismiss.",
                          font_size=12.0,
                          color=Secondary,
                        ),
                      ]),
                    ],
                  ),
                  enter=Grow(scale=0.94),
                  exit=Fade,
                  transition=card_tr,
                ),
              ],
            ),
            enter=Fade,
            exit=Fade,
            transition=exit_tr,
          ),
        )
      }

      let toast_nodes : Array[@Ui.ViewNode[WebStudioMsg, @Ui.NoEnv]] = []
      for toast in m.toasts {
        let tid = toast.id
        toast_nodes.push(
          @UiNative.with_presence(
            @UiNative.with_motion(
              @UiNative.box(
                class="bg-emerald-600 rounded-xl p-3",
                key="studio-toast-\{tid}",
                testid="studio-toast-\{tid}",
                [
                  @UiNative.vstack(spacing=2.0, align=Start, [
                    @UiNative.label(toast.title, font_size=13.0, weight=Bold),
                    @UiNative.label(toast.detail, font_size=11.0),
                  ]),
                ],
              ),
              card_tr,
              layout=true,
            ),
            enter=Slide(dx=0.0, dy=-12.0),
            exit=Fade,
            transition=exit_tr,
          ),
        )
      }

      @UiNative.vstack(
        spacing=12.0,
        align=Stretch,
        [
          controls,
          ..sheet_area,
          @UiNative.vstack(spacing=8.0, align=Stretch, toast_nodes),
        ],
      )
    }
    _ => {
      // Scene 4: 6-Card Interactive Vector Scene Gallery (HiDPI Canvas2D Face A)
      fn gallery_card(
        title : String,
        subtitle : String,
        card_key : String,
        content : @Ui.ViewNode[WebStudioMsg, @Ui.NoEnv],
        footer : @Ui.ViewNode[WebStudioMsg, @Ui.NoEnv]?,
      ) -> @Ui.ViewNode[WebStudioMsg, @Ui.NoEnv] {
        let items : Array[@Ui.ViewNode[WebStudioMsg, @Ui.NoEnv]] = [
          @UiNative.vstack(spacing=2.0, align=Start, [
            @UiNative.label(title, font_size=13.0, weight=Bold),
            @UiNative.label(subtitle, font_size=11.0, color=Secondary),
          ]),
          @UiNative.vstack(align=Center, [content]),
        ]
        if footer is Some(f) {
          items.push(f)
        }
        @UiNative.box(
          class="flex-1 bg-white border border-slate-200 rounded-2xl p-3",
          key=card_key,
          [@UiNative.vstack(spacing=8.0, align=Stretch, items)],
        )
      }

      let ring_btns = @UiNative.hstack(
        spacing=6.0,
        align=Center,
        [
          for pct in [25, 65, 100] => {
            let v = pct.to_double() / 100.0
            let active = (m.ring_progress - v).abs() < 0.05
            @UiNative.button(
              "\{pct}%",
              on_press=SetRingProgress(v),
              variant=if active { "accent" } else { "default" },
              testid="gal-ring-\{pct}",
            )
          }
        ],
      )

      let row1 = @UiNative.hstack(spacing=12.0, align=Stretch, [
        gallery_card(
          "Heart Like",
          "Squash · morph · 16 bursts · odometer",
          "gal-card-heart",
          @UiMotionDom.motion_view(
            m.gal_heart_ctl,
            props=@MotionWidget.Props::new(rate=scene_rate),
            radius=12.0,
            width=128.0,
            height=128.0,
            testid="gal-heart",
          ),
          None,
        ),
        gallery_card(
          "Weather Morph",
          "Sun -> Cloud -> Rain · tap to cycle",
          "gal-card-weather",
          @UiMotionDom.motion_view(
            m.weather_ctl,
            props=@MotionWidget.Props::new(rate=scene_rate),
            radius=12.0,
            width=128.0,
            height=128.0,
            testid="gal-weather",
          ),
          None,
        ),
        gallery_card(
          "Voice Recorder",
          "Circle <-> Stop + live waveform · tap",
          "gal-card-record",
          @UiMotionDom.motion_view(
            m.record_ctl,
            props=@MotionWidget.Props::new(rate=scene_rate),
            radius=12.0,
            width=128.0,
            height=128.0,
            testid="gal-record",
          ),
          None,
        ),
      ])

      let row2 = @UiNative.hstack(spacing=12.0, align=Stretch, [
        gallery_card(
          "Hold to Delete",
          "Press & hold fill · velocity drain",
          "gal-card-hold",
          @UiMotionDom.motion_view(
            m.hold_ctl,
            props=@MotionWidget.Props::new(rate=scene_rate),
            radius=12.0,
            width=176.0,
            height=104.0,
            testid="gal-hold",
          ),
          None,
        ),
        gallery_card(
          "SVG Map Pin Drop",
          "@MotionSvg map · interruptible pin",
          "gal-card-pin",
          @UiMotionDom.motion_view(
            m.pin_ctl,
            props=@MotionWidget.Props::new(rate=scene_rate),
            radius=12.0,
            width=176.0,
            height=124.0,
            testid="gal-pin",
          ),
          None,
        ),
        gallery_card(
          "Spring Progress Ring",
          "NumberInput smooth spring target",
          "gal-card-ring",
          @UiMotionDom.motion_view(
            m.ring_ctl,
            props=@MotionWidget.Props::new(rate=scene_rate),
            numbers=[("progress", m.ring_progress)],
            radius=12.0,
            width=128.0,
            height=96.0,
            testid="gal-ring",
          ),
          Some(ring_btns),
        ),
      ])

      let keyframe_strip = @UiNative.box(
        class="bg-white border border-slate-200 rounded-2xl p-4",
        key="studio-keyframes-card",
        [
          @UiNative.hstack(spacing=14.0, align=Center, [
            @UiNative.vstack(spacing=2.0, align=Start, [
              @UiNative.label(
                "Compositor Keyframes (animate-*)",
                font_size=13.0,
                weight=Bold,
              ),
              @UiNative.label(
                "Lowered to browser WAAPI KeyframeEffect with zero rAF ticks",
                font_size=11.0,
                color=Secondary,
              ),
            ]),
            @UiNative.spacer(grow=true),
            @UiNative.box(
              class="w-7 h-7 rounded-md bg-blue-500 animate-spin",
              key="kf-spin",
              [],
            ),
            @UiNative.box(
              class="w-7 h-7 rounded-full bg-emerald-500 animate-pulse",
              key="kf-pulse",
              [],
            ),
            @UiNative.box(
              class="w-7 h-7 rounded-lg bg-amber-500 animate-bounce",
              key="kf-bounce",
              [],
            ),
            @UiNative.box(
              class="w-6 h-6 rounded-full bg-rose-500 animate-ping",
              key="kf-ping",
              [],
            ),
          ]),
        ],
      )

      @UiNative.vstack(spacing=12.0, align=Stretch, key="studio-scene-3", [
        row1, row2, keyframe_strip,
      ])
    }
  }

  @UiNative.vstack(
    spacing=14.0,
    padding=@UiNative.Insets::all(18.0),
    align=Stretch,
    [top_bar, body],
  )
}

///|
pub fn web_showcase_app(
  stats_fn : () -> @UiMotionDom.DomMotionStats,
  on_slow_mo : (Bool) -> Unit,
  on_wake~ : () -> Unit = fn() { () },
) -> @Ui.UiComp[Unit, WebStudioModel, WebStudioMsg, @Ui.NoEnv] {
  @UiNative.component(
    "WebMotionShowcaseStudio",
    init=fn(ctx) {
      ctx.set({
        scene: 0,
        slow_mo: false,
        insp_a_open: false,
        insp_b_open: false,
        accent: 0,
        saves: 0,
        list_filter: 0,
        tasks: web_initial_tasks(),
        next_task_id: 4,
        sheet_open: false,
        toasts: [],
        next_toast_id: 1,
        switch_ctl: @MotionWidget.Controller::new(web_switch_scene()),
        badge_ctl: @MotionWidget.Controller::new(web_save_checkmark_scene()),
        heart_ctl: @MotionWidget.Controller::new(@MotionExamples.like().0),
        gal_heart_ctl: @MotionWidget.Controller::new(@MotionExamples.like().0),
        weather_ctl: @MotionWidget.Controller::new(@MotionExamples.weather().0),
        record_ctl: @MotionWidget.Controller::new(@MotionExamples.record().0),
        hold_ctl: @MotionWidget.Controller::new(@MotionExamples.hold().0),
        pin_ctl: @MotionWidget.Controller::new(@MotionExamples.pin_map().0),
        ring_ctl: @MotionWidget.Controller::new(@MotionExamples.ring().0),
        ring_progress: 0.65,
      })
    },
    update=fn(ctx, msg) {
      let m = ctx.model()
      match msg {
        SelectScene(s) => ctx.set({ ..m, scene: s, })
        ToggleSlowMo => {
          let next = !m.slow_mo
          on_slow_mo(next)
          ctx.set({ ..m, slow_mo: next, })
        }
        ToggleInspA => ctx.set({ ..m, insp_a_open: !m.insp_a_open, })
        ToggleInspB => ctx.set({ ..m, insp_b_open: !m.insp_b_open, })
        SetAccent(a) => ctx.set({ ..m, accent: a, })
        ToggleStudioNotif => {
          let next = !m.switch_ctl.bool_value("switch.on")
          m.switch_ctl.set_bool("switch.on", next)
          on_wake()
          ctx.set(m)
        }
        ToggleHeart => {
          let next = !m.heart_ctl.bool_value("like.liked")
          m.heart_ctl.set_bool("like.liked", next)
          on_wake()
          ctx.set(m)
        }
        StudioSave => {
          on_wake()
          ctx.set({ ..m, saves: m.saves + 1, })
        }
        SetRingProgress(v) => {
          on_wake()
          ctx.set({ ..m, ring_progress: v, })
        }
        SetListFilter(f) => ctx.set({ ..m, list_filter: f, })
        AddTask => {
          let id = m.next_task_id
          let next_tasks : Array[WebTask] = [
            {
              id,
              title: "New Spring Task #\{id}",
              subtitle: "Inserted with Pop(scale=0.94) + sibling FLIP",
              pinned: false,
            },
          ]
          for t in m.tasks {
            next_tasks.push(t)
          }
          ctx.set({ ..m, tasks: next_tasks, next_task_id: id + 1, })
        }
        TogglePinTask(tid) => {
          let pinned_list : Array[WebTask] = []
          let unpinned_list : Array[WebTask] = []
          for t in m.tasks {
            let updated = if t.id == tid {
              { ..t, pinned: !t.pinned, }
            } else {
              t
            }
            if updated.pinned {
              pinned_list.push(updated)
            } else {
              unpinned_list.push(updated)
            }
          }
          for t in unpinned_list {
            pinned_list.push(t)
          }
          ctx.set({ ..m, tasks: pinned_list, })
        }
        RemoveTask(tid) =>
          ctx.set({ ..m, tasks: m.tasks.filter(fn(t) { t.id != tid }), })
        ToggleSheet => ctx.set({ ..m, sheet_open: !m.sheet_open, })
        PushToast => {
          let id = m.next_toast_id
          let next_toasts : Array[WebToast] = [
            {
              id,
              title: "WAAPI Notification #\{id}",
              detail: "Slide(dy=-12) enter · additive compositor stack",
            },
          ]
          for t in m.toasts {
            next_toasts.push(t)
          }
          ctx.set({ ..m, toasts: next_toasts, next_toast_id: id + 1, })
        }
        DismissTopToast => {
          let next_toasts : Array[WebToast] = []
          for i in 1..<m.toasts.length() {
            next_toasts.push(m.toasts[i])
          }
          ctx.set({ ..m, toasts: next_toasts, })
        }
      }
    },
    view=fn(_ctx, m) { web_studio_view(m, stats_fn) },
  )
}
