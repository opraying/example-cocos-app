/// - **Overlay**: host-driven-reconciler — Effect UI Native reconciler bridging `@Ui.UiComp` / `@Reconciler.LiveTree` to `@UiHost.UiHostSession[Node]`.

///|
#derive(Eq)
priv enum UiNodeKind {
  Root
  Widget(@UiNative.NativeKind)
}

///|
let empty_native_props : Array[(String, NativeProp)] = []

///|
let empty_dyn_props : Array[(String, () -> NativeProp?)] = []

///|
let empty_dom_events : Array[(String, (@Ui.DomEventPayload) -> Unit)] = []

///|
fn merge_dom_events(
  events : Array[(String, @Ui.PreventDefault, (@Ui.DomEventPayload) -> Unit)],
) -> Array[(String, (@Ui.DomEventPayload) -> Unit)] {
  if events.is_empty() {
    return empty_dom_events
  }
  if events.length() == 1 {
    let ev = events[0]
    return [(ev.0, ev.2)]
  }
  let out : Array[(String, (@Ui.DomEventPayload) -> Unit)] = Array(
    capacity=events.length(),
  )
  for ev in events {
    let name = ev.0
    let handler = ev.2
    let mut merged = false
    for i = 0; i < out.length(); i = i + 1 {
      if out[i].0 == name {
        let prev = out[i].1
        out[i] = (
          name,
          fn(payload) {
            prev(payload)
            handler(payload)
          },
        )
        merged = true
        break
      }
    }
    if !merged {
      out.push((name, handler))
    }
  }
  out
}

///|
fn decode_ui_prop_fast(key : String, val : @Ui.PropValue) -> NativeProp? {
  match (key, val) {
    ("class", Str(s)) => Some(ClassName(s))
    ("text", Str(s)) => Some(Text(s))
    ("title", Str(s)) => Some(Title(s))
    ("testid", Str(s)) => Some(TestId(s))
    ("tooltip", Str(s)) => Some(Tooltip(s))
    ("variant", Str(s)) => Some(Variant(s))
    ("value", Str(s)) => Some(Value(s))
    ("placeholder", Str(s)) => Some(Placeholder(s))
    ("selected", Str(s)) => Some(Selected(s))
    ("symbol", Str(s)) => Some(Symbol(s))
    ("theme_scope", Str(s)) => Some(CustomProp("theme_scope", Str(s)))
    ("data_state", Str(s)) => Some(CustomProp("data_state", Str(s)))
    ("disabled", Bool(b)) => Some(Disabled(b))
    ("checked", Bool(b)) => Some(Checked(b))
    ("horizontal", Bool(b)) => Some(Horizontal(b))
    ("vertical", Bool(b)) => Some(Vertical(b))
    ("sticky", Bool(b)) => Some(Sticky(b))
    ("border", Bool(b)) => Some(Border(b))
    ("grow", Bool(b)) => Some(Grow(b))
    ("fill_cross", Bool(b)) => Some(FillCross(b))
    ("open", Bool(b)) => Some(Open(b))
    ("selectable", Bool(b)) => Some(Selectable(b))
    ("indeterminate", Bool(b)) => Some(Indeterminate(b))
    ("hover_enabled", Bool(b)) => Some(HoverEnabled(b))
    ("titlebar_safe_area", Bool(b)) => Some(TitlebarSafeArea(b))
    ("opacity", Num(n)) => Some(Opacity(n))
    ("scroll_offset_x", Num(n)) => Some(ScrollOffsetX(n))
    ("scroll_offset_y", Num(n)) => Some(ScrollOffsetY(n))
    ("corner_radius", Num(n)) => Some(CornerRadius(n))
    ("spacing", Num(n)) => Some(Spacing(n))
    ("row_gap", Num(n)) => Some(RowGap(n))
    ("column_gap", Num(n)) => Some(ColumnGap(n))
    ("width", Num(n)) => Some(Width(n))
    ("height", Num(n)) => Some(Height(n))
    ("min_width", Num(n)) => Some(MinWidth(n))
    ("max_width", Num(n)) => Some(MaxWidth(n))
    ("min_height", Num(n)) => Some(MinHeight(n))
    ("max_height", Num(n)) => Some(MaxHeight(n))
    ("flex_grow", Num(n)) => Some(FlexGrow(n))
    ("flex_shrink", Num(n)) => Some(FlexShrink(n))
    ("font_size", Num(n)) => Some(FontSize(n))
    ("num_value", Num(n)) => Some(NumValue(n))
    ("min", Num(n)) => Some(Min(n))
    ("max", Num(n)) => Some(Max(n))
    ("step", Num(n)) => Some(Step(n))
    ("pressed_opacity", Num(n)) => Some(PressedOpacity(n))
    ("padding", Num(n)) => Some(Padding(@UiHostCore.Insets::all(n)))
    _ => @UiHostCore.decode_host_prop(key, to_host_prop_value(val))
  }
}

///|
fn decode_dyn_num_prop(
  attr_key : String,
  compute : () -> String,
) -> (String, () -> NativeProp?)? {
  match attr_key.strip_prefix(@UiNative.DYN_NUM_ATTR_PREFIX) {
    Some(rest) => {
      let name = rest.to_owned()
      let thunk : (() -> NativeProp?)? = match name {
        "opacity" =>
          Some(fn() { Some(Opacity(@UiNative.eval_dyn_num(compute))) })
        "translate_x" =>
          Some(fn() { Some(TranslateX(@UiNative.eval_dyn_num(compute))) })
        "translate_y" =>
          Some(fn() { Some(TranslateY(@UiNative.eval_dyn_num(compute))) })
        "scale_x" =>
          Some(fn() { Some(ScaleX(@UiNative.eval_dyn_num(compute))) })
        "scale_y" =>
          Some(fn() { Some(ScaleY(@UiNative.eval_dyn_num(compute))) })
        "num_value" =>
          Some(fn() { Some(NumValue(@UiNative.eval_dyn_num(compute))) })
        "spacing" =>
          Some(fn() { Some(Spacing(@UiNative.eval_dyn_num(compute))) })
        "flex_grow" =>
          Some(fn() { Some(FlexGrow(@UiNative.eval_dyn_num(compute))) })
        "flex_shrink" =>
          Some(fn() { Some(FlexShrink(@UiNative.eval_dyn_num(compute))) })
        "width" => Some(fn() { Some(Width(@UiNative.eval_dyn_num(compute))) })
        "height" => Some(fn() { Some(Height(@UiNative.eval_dyn_num(compute))) })
        "min_width" =>
          Some(fn() { Some(MinWidth(@UiNative.eval_dyn_num(compute))) })
        "max_width" =>
          Some(fn() { Some(MaxWidth(@UiNative.eval_dyn_num(compute))) })
        "min_height" =>
          Some(fn() { Some(MinHeight(@UiNative.eval_dyn_num(compute))) })
        "max_height" =>
          Some(fn() { Some(MaxHeight(@UiNative.eval_dyn_num(compute))) })
        "row_gap" =>
          Some(fn() { Some(RowGap(@UiNative.eval_dyn_num(compute))) })
        "column_gap" =>
          Some(fn() { Some(ColumnGap(@UiNative.eval_dyn_num(compute))) })
        "scroll_offset_x" =>
          Some(fn() { Some(ScrollOffsetX(@UiNative.eval_dyn_num(compute))) })
        "scroll_offset_y" =>
          Some(fn() { Some(ScrollOffsetY(@UiNative.eval_dyn_num(compute))) })
        "corner_radius" =>
          Some(fn() { Some(CornerRadius(@UiNative.eval_dyn_num(compute))) })
        "font_size" =>
          Some(fn() { Some(FontSize(@UiNative.eval_dyn_num(compute))) })
        "min" => Some(fn() { Some(Min(@UiNative.eval_dyn_num(compute))) })
        "max" => Some(fn() { Some(Max(@UiNative.eval_dyn_num(compute))) })
        "step" => Some(fn() { Some(Step(@UiNative.eval_dyn_num(compute))) })
        "anchor_width" =>
          Some(fn() { Some(AnchorWidth(@UiNative.eval_dyn_num(compute))) })
        _ => None
      }
      match thunk {
        Some(t) => Some((name, t))
        None => None
      }
    }
    None => None
  }
}

///|
priv enum SpecMemo[Node] {
  MEmpty
  MLeaf(
    @Ui.RenderedNode,
    @Reconciler.SpecNode[
      @UiHost.HostNode[Node],
      UiNodeKind,
      NativeProp,
      @Ui.DomEventPayload,
    ],
  )
  MFrag(
    @Ui.RenderedNode,
    Array[
      @Reconciler.SpecNode[
        @UiHost.HostNode[Node],
        UiNodeKind,
        NativeProp,
        @Ui.DomEventPayload,
      ],
    ],
    Array[SpecMemo[Node]],
  )
  MElem(
    @Ui.RenderedNode,
    @Reconciler.SpecNode[
      @UiHost.HostNode[Node],
      UiNodeKind,
      NativeProp,
      @Ui.DomEventPayload,
    ],
    Array[SpecMemo[Node]],
  )
}

///|
fn[Node] memo_rendered(m : SpecMemo[Node]) -> @Ui.RenderedNode? {
  match m {
    MEmpty => None
    MLeaf(rn, _) => Some(rn)
    MFrag(rn, _, _) => Some(rn)
    MElem(rn, _, _) => Some(rn)
  }
}

///|
fn rendered_key(node : @Ui.RenderedNode) -> String? {
  match node {
    RElement(key=Some(k), ..) if !k.is_empty() => Some(k)
    _ => None
  }
}

///|
fn[Node] flatten_children_memo(
  children : Array[@Ui.RenderedNode],
  prev_memos : Array[SpecMemo[Node]]?,
  out_specs : Array[
    @Reconciler.SpecNode[
      @UiHost.HostNode[Node],
      UiNodeKind,
      NativeProp,
      @Ui.DomEventPayload,
    ],
  ],
) -> Array[SpecMemo[Node]] {
  let next_memos : Array[SpecMemo[Node]] = Array(capacity=children.length())
  let mut key_map : Map[String, SpecMemo[Node]]? = None
  for i, child in children {
    let mut matched : SpecMemo[Node]? = None
    match prev_memos {
      Some(pm) => {
        if i < pm.length() {
          match memo_rendered(pm[i]) {
            Some(prn) if physical_equal(child, prn) => matched = Some(pm[i])
            _ => ()
          }
        }
        if matched is None {
          match rendered_key(child) {
            Some(k) =>
              if pm.length() <= 8 {
                for prev_m in pm {
                  match memo_rendered(prev_m) {
                    Some(prn) =>
                      if rendered_key(prn) == Some(k) {
                        matched = Some(prev_m)
                        break
                      }
                    None => ()
                  }
                }
              } else {
                let map = match key_map {
                  Some(existing) => existing
                  None => {
                    let built : Map[String, SpecMemo[Node]] = Map(
                      [],
                      capacity=pm.length(),
                    )
                    for prev_m in pm {
                      match memo_rendered(prev_m) {
                        Some(prn) =>
                          match rendered_key(prn) {
                            Some(pk) =>
                              if !built.contains(pk) {
                                built[pk] = prev_m
                              }
                            None => ()
                          }
                        None => ()
                      }
                    }
                    key_map = Some(built)
                    built
                  }
                }
                matched = map.get(k)
              }
            None =>
              if i < pm.length() {
                match memo_rendered(pm[i]) {
                  Some(prn) if rendered_key(prn) is None =>
                    matched = Some(pm[i])
                  _ => ()
                }
              }
          }
        }
      }
      None => ()
    }
    next_memos.push(flatten_rendered_memo(child, matched, out_specs))
  }
  next_memos
}

///|
fn[Node] flatten_rendered_memo(
  node : @Ui.RenderedNode,
  prev_opt : SpecMemo[Node]?,
  out : Array[
    @Reconciler.SpecNode[
      @UiHost.HostNode[Node],
      UiNodeKind,
      NativeProp,
      @Ui.DomEventPayload,
    ],
  ],
) -> SpecMemo[Node] {
  match node {
    REmpty => MEmpty
    RText(s) => {
      if s.is_empty() {
        return MEmpty
      }
      match prev_opt {
        Some(MLeaf(prev_rn, prev_spec) as prev) if physical_equal(node, prev_rn) => {
          out.push(prev_spec)
          return prev
        }
        _ => ()
      }
      let spec : @Reconciler.SpecNode[
        @UiHost.HostNode[Node],
        UiNodeKind,
        NativeProp,
        @Ui.DomEventPayload,
      ] = @Reconciler.SpecNode::make(Widget(@UiNative.NativeKind::Label), props=[
        ("text", Text(s)),
      ])
      out.push(spec)
      MLeaf(node, spec)
    }
    RDynText(compute) => {
      match prev_opt {
        Some(MLeaf(prev_rn, prev_spec) as prev) if physical_equal(node, prev_rn) => {
          out.push(prev_spec)
          return prev
        }
        _ => ()
      }
      let spec : @Reconciler.SpecNode[
        @UiHost.HostNode[Node],
        UiNodeKind,
        NativeProp,
        @Ui.DomEventPayload,
      ] = @Reconciler.SpecNode::make(Widget(@UiNative.NativeKind::Label), dyn_props=[
        ("text", fn() { Some(Text(compute())) }),
      ])
      out.push(spec)
      MLeaf(node, spec)
    }
    RFragment(items) => {
      match prev_opt {
        Some(MFrag(prev_rn, prev_specs, _) as prev) if physical_equal(
            node, prev_rn,
          ) => {
          for s in prev_specs {
            out.push(s)
          }
          return prev
        }
        _ => ()
      }
      if items.is_empty() {
        return MFrag(node, [], [])
      }
      let prev_children = match prev_opt {
        Some(MFrag(_, _, pc)) => Some(pc)
        _ => None
      }
      let frag_specs : Array[
        @Reconciler.SpecNode[
          @UiHost.HostNode[Node],
          UiNodeKind,
          NativeProp,
          @Ui.DomEventPayload,
        ],
      ] = Array(capacity=items.length())
      let next_memos = flatten_children_memo(items, prev_children, frag_specs)
      for s in frag_specs {
        out.push(s)
      }
      MFrag(node, frag_specs, next_memos)
    }
    RElement(
      tag~,
      key~,
      ref_name~,
      attrs~,
      dyn_attrs~,
      props~,
      events~,
      children~,
    ) => {
      match prev_opt {
        Some(MElem(prev_rn, prev_spec, _) as prev) if physical_equal(
            node, prev_rn,
          ) => {
          out.push(prev_spec)
          return prev
        }
        _ => ()
      }
      let kind = @UiNative.NativeKind::from_tag(tag).unwrap_or(
        @UiNative.NativeKind::VStack,
      )
      let mut has_testid = false
      let mut has_text_prop = false
      let mut has_data_state = false
      let mut has_role = false
      let mut has_aria_label = false
      let mut has_aria_checked = false
      let mut has_aria_selected = false
      let mut keep_alive = false
      let mut has_pad_nums = false
      let mut pad_top = 0.0
      let mut pad_right = 0.0
      let mut pad_bottom = 0.0
      let mut pad_left = 0.0
      let decoded_props : Array[(String, NativeProp)] = if props.is_empty() &&
        attrs.is_empty() {
        empty_native_props
      } else {
        let acc : Array[(String, NativeProp)] = Array(
          capacity=props.length() + attrs.length() + 1,
        )
        for pair in props {
          match pair {
            ("keep_alive", Bool(ka)) => keep_alive = ka
            ("pad_top", Num(v)) => {
              has_pad_nums = true
              pad_top = v
            }
            ("pad_right", Num(v)) => {
              has_pad_nums = true
              pad_right = v
            }
            ("pad_bottom", Num(v)) => {
              has_pad_nums = true
              pad_bottom = v
            }
            ("pad_left", Num(v)) => {
              has_pad_nums = true
              pad_left = v
            }
            ("role", Str(v)) if !v.is_empty() => {
              has_role = true
              acc.push(("custom:role", CustomProp("role", Str(v))))
            }
            ("aria-label" | "aria_label", Str(v)) if !v.is_empty() => {
              has_aria_label = true
              acc.push(("custom:aria_label", CustomProp("aria_label", Str(v))))
            }
            ("aria-checked" | "aria_checked", Str(v)) if !v.is_empty() => {
              has_aria_checked = true
              acc.push(
                ("custom:aria_checked", CustomProp("aria_checked", Str(v))),
              )
            }
            ("aria-checked" | "aria_checked", Bool(b)) => {
              has_aria_checked = true
              acc.push(
                (
                  "custom:aria_checked",
                  CustomProp("aria_checked", Str(b.to_string())),
                ),
              )
            }
            ("aria-selected" | "aria_selected", Str(v)) if !v.is_empty() => {
              has_aria_selected = true
              acc.push(
                ("custom:aria_selected", CustomProp("aria_selected", Str(v))),
              )
            }
            ("aria-selected" | "aria_selected", Bool(b)) => {
              has_aria_selected = true
              acc.push(
                (
                  "custom:aria_selected",
                  CustomProp("aria_selected", Str(b.to_string())),
                ),
              )
            }
            _ =>
              match decode_ui_prop_fast(pair.0, pair.1) {
                Some(np) => {
                  let k = np.key()
                  match np {
                    Text(_) => has_text_prop = true
                    _ => ()
                  }
                  if !attrs.is_empty() {
                    match np {
                      TestId(_) => has_testid = true
                      CustomProp("data_state", _) => has_data_state = true
                      CustomProp("role", _) => has_role = true
                      CustomProp("aria_label", _) => has_aria_label = true
                      CustomProp("aria_checked", _) => has_aria_checked = true
                      CustomProp("aria_selected", _) => has_aria_selected = true
                      _ => ()
                    }
                  }
                  acc.push((k, np))
                }
                None =>
                  match kind {
                    Custom(_) =>
                      acc.push(
                        (
                          "custom:" + pair.0,
                          CustomProp(pair.0, to_host_prop_value(pair.1)),
                        ),
                      )
                    _ => ()
                  }
              }
          }
        }
        if has_pad_nums {
          acc.push(
            (
              "padding",
              Padding({
                top: pad_top,
                right: pad_right,
                bottom: pad_bottom,
                left: pad_left,
              }),
            ),
          )
        }
        for pair in attrs {
          match pair.0 {
            "novalidate"
            | "readonly"
            | "required"
            | "autofocus"
            | "multiple"
            | "download"
            | "hidden" if pair.1.is_empty() || pair.1 == "true" => {
              acc.push(
                ("attr:" + pair.0, CustomProp("attr:" + pair.0, Bool(true))),
              )
              continue
            }
            _ => ()
          }
          if pair.1.is_empty() {
            continue
          }
          match pair.0 {
            "data-testid" if !has_testid => {
              has_testid = true
              acc.push(("testid", TestId(pair.1)))
            }
            "data-state" if !has_data_state => {
              has_data_state = true
              acc.push(
                ("custom:data_state", CustomProp("data_state", Str(pair.1))),
              )
            }
            "role" if !has_role => {
              has_role = true
              acc.push(("custom:role", CustomProp("role", Str(pair.1))))
            }
            "aria-label" if !has_aria_label => {
              has_aria_label = true
              acc.push(
                ("custom:aria_label", CustomProp("aria_label", Str(pair.1))),
              )
            }
            "aria-checked" if !has_aria_checked => {
              has_aria_checked = true
              acc.push(
                ("custom:aria_checked", CustomProp("aria_checked", Str(pair.1))),
              )
            }
            "aria-selected" if !has_aria_selected => {
              has_aria_selected = true
              acc.push(
                (
                  "custom:aria_selected",
                  CustomProp("aria_selected", Str(pair.1)),
                ),
              )
            }
            other =>
              if other != "class" &&
                other != "disabled" &&
                other != "placeholder" &&
                @UiHostCore.map_custom_html_attr(other) is Some(_) {
                acc.push(
                  ("attr:" + other, CustomProp("attr:" + other, Str(pair.1))),
                )
              }
          }
        }
        acc
      }
      let decoded_dyn_props : Array[(String, () -> NativeProp?)] = if dyn_attrs.is_empty() {
        empty_dyn_props
      } else {
        let out_dyn : Array[(String, () -> NativeProp?)] = Array(
          capacity=dyn_attrs.length(),
        )
        for pair in dyn_attrs {
          let attr_key = pair.0
          let compute = pair.1
          if attr_key == "ui_prop:text" {
            has_text_prop = true
          }
          let resolved : (String, () -> NativeProp?)? = match
            decode_dyn_num_prop(attr_key, compute) {
            Some(entry) => Some(entry)
            None =>
              match dyn_prop_key(attr_key) {
                Some(canon_k) =>
                  Some(
                    (
                      canon_k,
                      fn() {
                        @UiHostCore.decode_host_dyn_prop(attr_key, compute())
                      },
                    ),
                  )
                None =>
                  if attr_key != "class" &&
                    attr_key != "disabled" &&
                    attr_key != "placeholder" &&
                    @UiHostCore.map_custom_html_attr(attr_key) is Some(_) {
                    Some(
                      (
                        "attr:" + attr_key,
                        fn() {
                          Some(CustomProp("attr:" + attr_key, Str(compute())))
                        },
                      ),
                    )
                  } else {
                    None
                  }
              }
          }
          match resolved {
            Some((canon_k, thunk)) => {
              let mut replaced = false
              for i, existing in out_dyn {
                if existing.0 == canon_k {
                  out_dyn[i] = (canon_k, thunk)
                  replaced = true
                  break
                }
              }
              if !replaced {
                out_dyn.push((canon_k, thunk))
              }
            }
            None => ()
          }
        }
        out_dyn
      }
      let prev_children = match prev_opt {
        Some(MElem(_, _, pc)) => Some(pc)
        _ => None
      }
      let (flat_children, next_memos) : (
        Array[
          @Reconciler.SpecNode[
            @UiHost.HostNode[Node],
            UiNodeKind,
            NativeProp,
            @Ui.DomEventPayload,
          ],
        ],
        Array[SpecMemo[Node]],
      ) = if (
          kind.is_container() ||
          (kind == @UiNative.NativeKind::Paragraph && !has_text_prop)
        ) &&
        !children.is_empty() {
        let arr : Array[
          @Reconciler.SpecNode[
            @UiHost.HostNode[Node],
            UiNodeKind,
            NativeProp,
            @Ui.DomEventPayload,
          ],
        ] = Array(capacity=children.length())
        let nm = flatten_children_memo(children, prev_children, arr)
        (arr, nm)
      } else {
        ([], [])
      }
      let clean_ref = match ref_name {
        Some(s) if !s.is_empty() => Some(s)
        _ => None
      }
      let spec = @Reconciler.SpecNode::make(
        Widget(kind),
        key?,
        ref_name?=clean_ref,
        props=decoded_props,
        dyn_props=decoded_dyn_props,
        events=merge_dom_events(events),
        children=flat_children,
        keep_alive~,
      )
      out.push(spec)
      MElem(node, spec, next_memos)
    }
  }
}

///|
fn[Node] flatten_root_spec_memo(
  node : @Ui.RenderedNode,
  prev_opt : SpecMemo[Node]?,
) -> (
  @Reconciler.SpecNode[
    @UiHost.HostNode[Node],
    UiNodeKind,
    NativeProp,
    @Ui.DomEventPayload,
  ],
  SpecMemo[Node],
) {
  let children : Array[
    @Reconciler.SpecNode[
      @UiHost.HostNode[Node],
      UiNodeKind,
      NativeProp,
      @Ui.DomEventPayload,
    ],
  ] = []
  let next_memo = flatten_rendered_memo(node, prev_opt, children)
  (@Reconciler.SpecNode::make(Root, children~), next_memo)
}

///|
/// Handle to a mounted Effect UI Native application reconciled against `UiHostSession[Node]`.
pub struct MountedNativeRoot[Node, Model, Msg] {
  priv tree : Ref[@Ui.MountedTree[Model, Msg]]
  priv live_tree : Ref[
    @Reconciler.LiveTree[
      @UiHost.HostNode[Node],
      UiNodeKind,
      NativeProp,
      @Ui.DomEventPayload,
    ]?,
  ]
  priv session : @UiHost.UiHostSession[Node]
  priv send_fn : (Msg) -> Unit
  priv flush_fn : () -> Unit
  priv needs_flush_fn : () -> Bool
  priv reload_fn : (Json) -> Unit
  priv dispose_fn : () -> Unit
  priv app_override_dark : Ref[Bool?]
  priv last_host_dark : Ref[Bool?]
  priv theme_owner : Ref[@Reactive.Owner?]
  priv disposed : Ref[Bool]
}

///|
/// Read the current root `Model`.
pub fn[Node, Model, Msg] MountedNativeRoot::model(
  self : MountedNativeRoot[Node, Model, Msg],
) -> Model {
  self.tree.val.model()
}

///|
/// Dispatch a typed `Msg` into the mounted application (flushing immediately or via `schedule_flush`).
pub fn[Node, Model, Msg] MountedNativeRoot::send(
  self : MountedNativeRoot[Node, Model, Msg],
  msg : Msg,
) -> Unit {
  (self.send_fn)(msg)
}

///|
/// Reconcile any pending rendered tree changes into the native host immediately.
pub fn[Node, Model, Msg] MountedNativeRoot::flush(
  self : MountedNativeRoot[Node, Model, Msg],
) -> Unit {
  (self.flush_fn)()
}

///|
/// Whether rendered state changed since the last flush (a flush is due or
/// scheduled). Hosts that drive frames themselves can skip `flush` when this
/// is false instead of re-rendering an unchanged tree.
pub fn[Node, Model, Msg] MountedNativeRoot::needs_flush(
  self : MountedNativeRoot[Node, Model, Msg],
) -> Bool {
  (self.needs_flush_fn)()
}

///|
/// Re-run the persistent `@Taffy.LayoutTree` pass at the current `host.viewport_size()`
/// and diff `set_frame` updates without re-rendering any VNodes.
pub fn[Node, Model, Msg] MountedNativeRoot::relayout(
  self : MountedNativeRoot[Node, Model, Msg],
) -> Unit {
  self.session.relayout()
}

///|
/// Measure the intrinsic `(width, height)` of the mounted tree at `max_width`
/// (and optional `max_height`) using `@Taffy.LayoutTree`, without mutating any
/// native view frames.
pub fn[Node, Model, Msg] MountedNativeRoot::measure_content_size(
  self : MountedNativeRoot[Node, Model, Msg],
  max_width~ : Double,
  max_height? : Double,
) -> (Double, Double) {
  (self.flush_fn)()
  self.session.measure_content_size(max_width~, max_height?)
}

///|
/// Advance active `AnimValue` and `LayoutAnimation` frame interpolations deterministically by `dt_ms` milliseconds.
/// Returns `true` while any animation remains in flight.
pub fn[Node, Model, Msg] MountedNativeRoot::advance_frame_ms(
  self : MountedNativeRoot[Node, Model, Msg],
  dt_ms : Double,
) -> Bool {
  self.session.advance_frame_ms(dt_ms)
}

///|
/// Arm a `LayoutAnimation` config so the next layout pass smoothly interpolates moved/resized frames.
pub fn[Node, Model, Msg] MountedNativeRoot::configure_next_layout_animation(
  self : MountedNativeRoot[Node, Model, Msg],
  config : @UiNative.LayoutAnimationConfig,
) -> Unit {
  self.session.configure_next_layout_animation(config)
}

///|
/// Arm a transaction-level `AnimTransition` so the next commit pass animates moved/resized
/// frames and visual properties smoothly.
pub fn[Node, Model, Msg] MountedNativeRoot::configure_next_animation(
  self : MountedNativeRoot[Node, Model, Msg],
  transition : @UiNative.AnimTransition,
) -> Unit {
  self.session.configure_next_animation(transition)
}

///|
/// Return `true` if any `AnimValue`, `LayoutAnimation`, or Tailwind transition is still in flight.
pub fn[Node, Model, Msg] MountedNativeRoot::has_active_animations(
  self : MountedNativeRoot[Node, Model, Msg],
) -> Bool {
  self.session.has_active_animations()
}

///|
/// Drive this root's design system and dark mode from reactive sources
/// (Component Authoring Spec §3.7 v2: there is no ambient theme). Typical
/// use binds the app's `KitEnv`:
/// `root.bind_theme(design=fn() { env.design() }, dark=fn() { env.dark.get() })`.
/// The getters run inside a render effect; whenever a signal they read
/// changes, the session is re-styled. A later call replaces the binding;
/// `dispose` releases it.
pub fn[Node, Model, Msg] MountedNativeRoot::bind_theme(
  self : MountedNativeRoot[Node, Model, Msg],
  design~ : () -> @TailwindTokens.DesignSystemSpec,
  dark~ : () -> Bool,
) -> Unit {
  match self.theme_owner.val {
    Some(owner) => owner.dispose()
    None => ()
  }
  self.theme_owner.val = None
  if self.disposed.val {
    return
  }
  let last_design : Ref[@TailwindTokens.DesignSystemSpec?] = Ref(None)
  let last_dark : Ref[Bool?] = Ref(None)
  let session = self.session
  let app_override_dark = self.app_override_dark
  let disposed = self.disposed
  let owner = @Reactive.Graph::default_graph().render_effect(fn() {
    let ds = design()
    let d = dark()
    if disposed.val {
      return
    }
    if last_design.val != Some(ds) {
      last_design.val = Some(ds)
      session.set_design_system(ds)
    }
    if last_dark.val != Some(d) {
      last_dark.val = Some(d)
      app_override_dark.val = Some(d)
      session.set_dark_mode(d)
    }
  })
  self.theme_owner.val = Some(owner)
}

///|
/// Switch the active Fabric `DesignSystemSpec` at runtime and re-style the live tree immediately.
pub fn[Node, Model, Msg] MountedNativeRoot::set_design_system(
  self : MountedNativeRoot[Node, Model, Msg],
  design : @TailwindTokens.DesignSystemSpec,
) -> Unit {
  self.session.set_design_system(design)
}

///|
/// Register or update a named subtree `DesignSystemSpec` override (`theme_scope`)
/// and re-style the live tree immediately.
pub fn[Node, Model, Msg] MountedNativeRoot::set_scoped_design_system(
  self : MountedNativeRoot[Node, Model, Msg],
  scope : String,
  design : @TailwindTokens.DesignSystemSpec,
  dark? : Bool,
) -> Unit {
  self.session.set_scoped_design_system(scope, design, dark?)
}

///|
/// Switch light/dark appearance at runtime (`dark:`) and re-style the live tree immediately.
pub fn[Node, Model, Msg] MountedNativeRoot::set_dark_mode(
  self : MountedNativeRoot[Node, Model, Msg],
  dark : Bool,
) -> Unit {
  let prev = self.last_host_dark.val
  self.last_host_dark.val = Some(dark)
  match self.app_override_dark.val {
    Some(app_dark) if prev is None || prev == Some(dark) => {
      self.session.set_dark_mode(app_dark)
      return
    }
    Some(_) => self.app_override_dark.val = None
    None => ()
  }
  self.session.set_dark_mode(dark)
}

///|
/// Switch window active/key state (`window-inactive:`) and re-style immediately.
pub fn[Node, Model, Msg] MountedNativeRoot::set_window_active(
  self : MountedNativeRoot[Node, Model, Msg],
  active : Bool,
) -> Unit {
  self.session.set_window_active(active)
}

///|
/// Switch accessibility reduce-motion preference (`motion-reduce:`) and re-style immediately.
pub fn[Node, Model, Msg] MountedNativeRoot::set_reduce_motion(
  self : MountedNativeRoot[Node, Model, Msg],
  reduce : Bool,
) -> Unit {
  self.session.set_reduce_motion(reduce)
}

///|
/// Switch layout direction (`rtl:` / `dir`) and re-style/relayout immediately.
pub fn[Node, Model, Msg] MountedNativeRoot::set_rtl(
  self : MountedNativeRoot[Node, Model, Msg],
  rtl : Bool,
) -> Unit {
  self.session.set_rtl(rtl)
}

///|
/// Update the safe-area insets used for `safe-t`/`safe-b`/`safe-l`/`safe-r`/`safe-x`/`safe-y` and `titlebar_safe_area`.
pub fn[Node, Model, Msg] MountedNativeRoot::set_safe_area(
  self : MountedNativeRoot[Node, Model, Msg],
  insets : @UiNative.Insets,
) -> Unit {
  self.session.set_safe_area(insets)
}

///|
/// Collect all non-empty `class` strings currently mounted across the live tree.
pub fn[Node, Model, Msg] MountedNativeRoot::class_lists(
  self : MountedNativeRoot[Node, Model, Msg],
) -> Array[String] {
  self.session.class_lists()
}

///|
/// Total number of `@Taffy.LayoutTree` compute passes executed on this root.
pub fn[Node, Model, Msg] MountedNativeRoot::layout_pass_count(
  self : MountedNativeRoot[Node, Model, Msg],
) -> Int32 {
  self.session.layout_pass_count()
}

///|
/// Per-frame performance ring buffer recording reconcile, style, layout, and commit timing.
pub fn[Node, Model, Msg] MountedNativeRoot::frame_profiler(
  self : MountedNativeRoot[Node, Model, Msg],
) -> @Fabric.FrameProfiler {
  self.session.frame_profiler()
}

///|
/// Latest layout frame computed for `node`, if it is a mounted node with an engine layout.
pub fn[Node : Eq, Model, Msg] MountedNativeRoot::frame_of(
  self : MountedNativeRoot[Node, Model, Msg],
  node : Node,
) -> @Taffy.Rect? {
  self.session.frame_of(node)
}

///|
/// Drain pending async commands and queries, flushing reconciled patches after settling.
pub async fn[Node, Model, Msg] MountedNativeRoot::settle(
  self : MountedNativeRoot[Node, Model, Msg],
  budget~ : Int32 = 256,
) -> Unit {
  self.tree.val.settle(budget~)
  (self.flush_fn)()
  self.tree.val.settle(budget~)
  (self.flush_fn)()
}

///|
/// Drain pending async commands and queries within a millisecond wall-clock deadline.
pub async fn[Node, Model, Msg] MountedNativeRoot::settle_with_budget(
  self : MountedNativeRoot[Node, Model, Msg],
  budget_ms~ : Int32 = 500,
) -> Bool {
  let settled1 = self.tree.val.settle_with_budget(budget_ms~)
  (self.flush_fn)()
  let settled2 = self.tree.val.settle_with_budget(budget_ms~)
  (self.flush_fn)()
  settled1 && settled2
}

///|
/// Export serializable component & query state as JSON for state-preserving hot reload.
pub fn[Node, Model, Msg] MountedNativeRoot::export_state_json(
  self : MountedNativeRoot[Node, Model, Msg],
) -> Json {
  self.tree.val.export_state_json()
}

///|
/// Hot-reload the mounted component tree in-place from a previously exported state JSON snapshot.
pub fn[Node, Model, Msg] MountedNativeRoot::reload_state_json(
  self : MountedNativeRoot[Node, Model, Msg],
  state : Json,
) -> Unit {
  (self.reload_fn)(state)
}

///|
/// Look up the live host widget currently bound to `elem_ref`.
pub fn[Node, Model, Msg, N] MountedNativeRoot::node_by_ref(
  self : MountedNativeRoot[Node, Model, Msg],
  elem_ref : @Ui.ElemRef[N],
) -> Node? {
  match self.live_tree.val {
    Some(lt) => lt.node_by_ref(elem_ref.name()).map(fn(live) { live.node })
    None => None
  }
}

///|
/// Look up the live `UiHostSession` node id currently bound to ref name `ref_name`.
pub fn[Node, Model, Msg] MountedNativeRoot::node_id_by_ref_name(
  self : MountedNativeRoot[Node, Model, Msg],
  ref_name : String,
) -> Int32? {
  match self.live_tree.val {
    Some(lt) => lt.node_by_ref(ref_name).map(fn(live) { live.id })
    None => None
  }
}

///|
/// Return the folded component-tree `<head>` entries for SSR or DOM head sync.
pub fn[Node, Model, Msg] MountedNativeRoot::resolved_head(
  self : MountedNativeRoot[Node, Model, Msg],
) -> @Ui.ResolvedHead {
  self.tree.val.resolved_head()
}

///|
/// Access the underlying `@Ui.RuntimeContext` (including its reactive `Graph`).
pub fn[Node, Model, Msg] MountedNativeRoot::runtime(
  self : MountedNativeRoot[Node, Model, Msg],
) -> @Ui.RuntimeContext {
  self.tree.val.runtime()
}

///|
/// Access the underlying `@UiHost.UiHostSession[Node]`.
pub fn[Node, Model, Msg] MountedNativeRoot::session(
  self : MountedNativeRoot[Node, Model, Msg],
) -> @UiHost.UiHostSession[Node] {
  self.session
}

///|
/// Unmount the application, detach & destroy all live native widgets, and dispose subscriptions.
pub fn[Node, Model, Msg] MountedNativeRoot::dispose(
  self : MountedNativeRoot[Node, Model, Msg],
) -> Unit {
  (self.dispose_fn)()
}

///|
/// Mount a requirement-free `@Ui.UiComp` onto a native host via `HostOps[Node]`.
pub fn[Node, Props, Model, Msg] mount_root(
  host : @UiHost.HostOps[Node],
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  initial_url~ : String = "/",
  hydrated_state? : Json,
  graph? : @Reactive.Graph,
  auto_flush? : Bool,
  device? : @UiNative.DeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  design_hub? : @UiNative.DesignHub,
  profiler? : @Fabric.FrameProfiler,
  clock_us? : () -> Int64,
  setup_session? : (@UiHost.UiHostSession[Node]) -> Unit,
) -> MountedNativeRoot[Node, Model, Msg] {
  mount_root_host(
    host,
    comp,
    props,
    use_engine_layout=host.engine_layout,
    initial_url~,
    hydrated_state?,
    graph?,
    auto_flush?,
    device?,
    design?,
    design_hub?,
    profiler?,
    clock_us?,
    setup_session?,
  )
}

///|
/// Mount a requirement-free `@Ui.UiComp` onto a host that owns layout natively
/// (for example browser DOM / CSS via `UiNativeDom`). Unlike `mount_root`, this
/// skips building the Taffy layout tree even if `host.engine_layout` were true.
pub fn[Node, Props, Model, Msg] mount_root_host_layout(
  host : @UiHost.HostOps[Node],
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  initial_url~ : String = "/",
  hydrated_state? : Json,
  graph? : @Reactive.Graph,
  auto_flush? : Bool,
  device? : @UiNative.DeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  design_hub? : @UiNative.DesignHub,
  profiler? : @Fabric.FrameProfiler,
  clock_us? : () -> Int64,
  setup_session? : (@UiHost.UiHostSession[Node]) -> Unit,
) -> MountedNativeRoot[Node, Model, Msg] {
  mount_root_host(
    host,
    comp,
    props,
    use_engine_layout=false,
    initial_url~,
    hydrated_state?,
    graph?,
    auto_flush?,
    device?,
    design?,
    design_hub?,
    profiler?,
    clock_us?,
    setup_session?,
  )
}

///|
/// Mount a requirement-free `@Ui.UiComp` into an existing `@UiHost.UiHostSession[Node]`
/// under `anchor`. When `owns_session` is `false` (shared session hosting e.g.
/// `UiKitHostRegistry` or `HostGuestUi`), session-wide hooks, default-graph schedule
/// hooks, and `session.dispose()` remain under the caller's ownership.
pub fn[Node, Props, Model, Msg] mount_into_session(
  session : @UiHost.UiHostSession[Node],
  anchor : @UiHost.HostNode[Node],
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  schedule_flush? : ((() -> Unit) -> Unit)?,
  initial_url~ : String = "/",
  hydrated_state? : Json,
  graph? : @Reactive.Graph,
  auto_flush~ : Bool = true,
  owns_session~ : Bool = false,
  restore~ : Bool = true,
  is_server~ : Bool = false,
  on_host_effect? : (String, String, String) -> String?,
  on_runtime? : (@Ui.RuntimeContext) -> Unit,
  on_flush? : () -> Unit,
  on_dispose? : () -> Unit,
) -> MountedNativeRoot[Node, Model, Msg] {
  mount_into_session_impl(
    session,
    anchor,
    comp,
    props,
    schedule_flush?,
    initial_url~,
    hydrated_state?,
    graph?,
    auto_flush~,
    owns_session~,
    restore~,
    is_server~,
    on_host_effect?,
    on_runtime?,
    on_flush?,
    on_dispose?,
  )
}

///|
fn[Node, Props, Model, Msg] mount_into_session_impl(
  session : @UiHost.UiHostSession[Node],
  anchor : @UiHost.HostNode[Node],
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  schedule_flush? : ((() -> Unit) -> Unit)?,
  initial_url~ : String = "/",
  hydrated_state? : Json,
  graph? : @Reactive.Graph,
  auto_flush~ : Bool = true,
  owns_session~ : Bool = false,
  restore~ : Bool = true,
  is_server~ : Bool = false,
  on_host_effect? : (String, String, String) -> String?,
  on_runtime? : (@Ui.RuntimeContext) -> Unit,
  on_flush? : () -> Unit,
  on_dispose? : () -> Unit,
) -> MountedNativeRoot[Node, Model, Msg] {
  let root_live = anchor
  let dyn_graph = graph.unwrap_or(@Reactive.Graph::default_graph())
  let effective_auto_flush = auto_flush
  let effective_schedule_flush : ((() -> Unit) -> Unit)? = match
    schedule_flush {
    Some(s) => s
    None => None
  }
  let disposed : Ref[Bool] = Ref(false)
  let dirty : Ref[Bool] = Ref(false)
  let patches_dirty : Ref[Bool] = Ref(false)
  let scheduled : Ref[Bool] = Ref(false)
  let flushing : Ref[Bool] = Ref(false)
  let needs_reflush : Ref[Bool] = Ref(false)
  let in_send_depth : Ref[Int32] = Ref(0)
  let deferred_layout_reports : Array[(@UiHost.HostNode[Node], @Taffy.Rect)] = []
  let app_override_dark : Ref[Bool?] = Ref(None)
  let last_host_dark : Ref[Bool?] = Ref(None)
  let theme_owner : Ref[@Reactive.Owner?] = Ref(None)
  let tree_ref : Ref[@Ui.MountedTree[Model, Msg]?] = Ref(None)
  let live_tree_ref : Ref[
    @Reconciler.LiveTree[
      @UiHost.HostNode[Node],
      UiNodeKind,
      NativeProp,
      @Ui.DomEventPayload,
    ]?,
  ] = Ref(None)
  let prev_spec_memo : Ref[SpecMemo[Node]?] = Ref(None)
  let flush_ref : Ref[() -> Unit] = Ref(fn() { () })
  fn flush_if_dirty() -> Unit {
    if dirty.val && !disposed.val {
      (flush_ref.val)()
    }
  }
  if owns_session {
    session.set_runtime_hooks(
      on_before_input=fn() { in_send_depth.val += 1 },
      on_after_input=fn() {
        if in_send_depth.val > 0 {
          in_send_depth.val -= 1
        }
        if in_send_depth.val == 0 {
          flush_if_dirty()
        }
      },
      on_async_style_dirty=Some(fn() {
        if disposed.val {
          return
        }
        if in_send_depth.val > 0 {
          dirty.val = true
        } else {
          session.restyle_and_commit()
        }
      }),
    )
  }
  fn strip_custom_key_prefix(key : String) -> String {
    if key.has_prefix("custom:") {
      key.unsafe_substring(start=7, end=key.length())
    } else {
      key
    }
  }
  fn host_prop_matches_value(
    prop : @UiHostCore.HostProp,
    val : @UiHostCore.HostPropValue,
  ) -> @UiHostCore.HostProp? {
    match (prop, val) {
      (Value(_), Str(s)) => Some(Value(s))
      (Checked(_), Bool(b)) => Some(Checked(b))
      (Selected(_), Str(s)) => Some(Selected(s))
      (NumValue(_), Num(n)) => Some(NumValue(n))
      (CustomProp(k, prev), next_v) =>
        match (prev, next_v) {
          (Str(_), Str(_))
          | (Num(_), Num(_))
          | (Bool(_), Bool(_))
          | (Bytes(_), Bytes(_)) => Some(CustomProp(k, next_v))
          _ => None
        }
      _ => None
    }
  }
  fn match_controlled_prop_by_value(
    live : @UiHost.HostNode[Node],
    val : @UiHostCore.HostPropValue,
  ) -> (String, @UiHostCore.HostProp)? {
    let matches : Array[(String, @UiHostCore.HostProp)] = []
    for cp in session.controlled_props_for(live.kind) {
      let bare = strip_custom_key_prefix(cp)
      let ck = "custom:" + bare
      match live.props.get(bare) {
        Some(prev) =>
          match host_prop_matches_value(prev, val) {
            Some(actual) => matches.push((bare, actual))
            None => ()
          }
        None => ()
      }
      match live.props.get(ck) {
        Some(prev) =>
          match host_prop_matches_value(prev, val) {
            Some(actual) => matches.push((ck, actual))
            None => ()
          }
        None => ()
      }
    }
    if matches.length() == 1 {
      Some(matches[0])
    } else {
      None
    }
  }
  fn dispatch_host_event(
    live : @UiHost.HostNode[Node],
    ev : @UiHostCore.HostEvent,
  ) -> Unit {
    if live.disposed || disposed.val {
      return
    }
    guard live_tree_ref.val is Some(lt) else { return }
    fn dispatch_any(
      names : ArrayView[String],
      payload : @Ui.DomEventPayload,
    ) -> Unit {
      for name in names {
        ignore(lt.dispatch_event(live, name, payload))
      }
    }
    fn run_controlled_event(on_event : () -> Unit) -> Unit {
      on_event()
      // Flush accepted controlled edits synchronously BEFORE `notify_controlled_change`
      // compares `actual` vs `wanted`. Otherwise `in_send_depth > 0` or async
      // `schedule_flush` leaves `wanted` stale, causing a spurious revert-then-reapply
      // ping-pong that clamps DOM/native input cursors back to index 0!
      if (dirty.val || patches_dirty.val || needs_reflush.val) &&
        !flushing.val &&
        !disposed.val {
        (flush_ref.val)()
      }
    }
    fn dispatch_controlled_event(
      bare_key : String,
      builtin_actual : @UiHostCore.HostProp,
      custom_actual : @UiHostCore.HostPropValue,
      on_event : () -> Unit,
    ) -> Unit {
      let on_event_synced = fn() { run_controlled_event(on_event) }
      let ck = "custom:" + bare_key
      if live.props.contains(bare_key) &&
        session.is_controlled_prop(live.kind, bare_key) {
        lt.notify_controlled_change(
          live, bare_key, builtin_actual, on_event_synced,
        )
      } else if live.props.contains(ck) &&
        session.is_controlled_prop(live.kind, ck) {
        lt.notify_controlled_change(
          live,
          ck,
          CustomProp(bare_key, custom_actual),
          on_event_synced,
        )
      } else if live.kind is Custom(_) {
        match match_controlled_prop_by_value(live, custom_actual) {
          Some((key, actual_prop)) =>
            lt.notify_controlled_change(live, key, actual_prop, on_event_synced)
          None =>
            if session.is_controlled_prop(live.kind, bare_key) {
              lt.notify_controlled_change(
                live, bare_key, builtin_actual, on_event_synced,
              )
            } else {
              on_event()
            }
        }
      } else if session.is_controlled_prop(live.kind, bare_key) {
        lt.notify_controlled_change(
          live, bare_key, builtin_actual, on_event_synced,
        )
      } else {
        on_event()
      }
    }
    match ev {
      Press => dispatch_any(["click", "press"], @Ui.DomEventPayload::make())
      PressIn => dispatch_any(["press_in"], @Ui.DomEventPayload::make())
      PressOut => dispatch_any(["press_out"], @Ui.DomEventPayload::make())
      Hover(entered) =>
        dispatch_any(["hover"], @Ui.DomEventPayload::make(checked=entered))
      Focus(is_focused) => {
        let direct_name = if is_focused { "focus" } else { "blur" }
        let bubble_name = if is_focused { "focusin" } else { "focusout" }
        let payload = @Ui.DomEventPayload::make(checked=is_focused)
        let handled_direct = lt.dispatch_event(live, direct_name, payload)
        if !handled_direct {
          ignore(lt.dispatch_event(live, bubble_name, payload))
        }
        let mut cur = live.parent
        while cur is Some(parent) {
          if !parent.disposed {
            ignore(lt.dispatch_event(parent, bubble_name, payload))
          }
          cur = parent.parent
        }
      }
      Refresh => dispatch_any(["refresh"], @Ui.DomEventPayload::make())
      Dismiss => dispatch_any(["dismiss"], @Ui.DomEventPayload::make())
      KeyDown(k) => {
        let payload = @Ui.DomEventPayload::make(key=k)
        dispatch_any(["keydown"], payload)
        if k == "Enter" &&
          !payload.is_default_prevented() &&
          (live.kind == TextField || live.kind == SearchField) {
          let cur_val = match live.last_edit_val {
            Some(s) => s
            None =>
              match live.props.get("value") {
                Some(Value(s)) => s
                _ => ""
              }
          }
          dispatch_any(["submit"], @Ui.DomEventPayload::make(value=cur_val))
        }
      }
      Edit(s) =>
        dispatch_controlled_event("value", Value(s), Str(s), fn() {
          dispatch_any(["input", "edit"], @Ui.DomEventPayload::make(value=s))
        })
      ChangeBool(b) =>
        dispatch_controlled_event("checked", Checked(b), Bool(b), fn() {
          dispatch_any(["change"], @Ui.DomEventPayload::make(checked=b))
        })
      ChangeStr(s) =>
        dispatch_controlled_event("selected", Selected(s), Str(s), fn() {
          dispatch_any(["change", "select"], @Ui.DomEventPayload::make(value=s))
        })
      ChangeNum(v) =>
        dispatch_controlled_event("num_value", NumValue(v), Num(v), fn() {
          dispatch_any(
            ["change"],
            @Ui.DomEventPayload::make(value=v.to_string()),
          )
        })
      Scroll(x, y) =>
        dispatch_any(["scroll"], @Ui.DomEventPayload::make(value="\{x},\{y}"))
      Pan(phase, g) => {
        let ev_name = match phase {
          Start => "pan_start"
          Move => "pan_move"
          End => "pan_end"
          Cancel => "pan_cancel"
        }
        dispatch_any([ev_name], @Ui.DomEventPayload::make(value=g.encode()))
      }
      PointerDown(x, y, t) =>
        dispatch_any(
          ["pointerdown"],
          @Ui.DomEventPayload::make(value="\{x},\{y},\{t}"),
        )
      PointerMove(x, y, t) =>
        dispatch_any(
          ["pointermove"],
          @Ui.DomEventPayload::make(value="\{x},\{y},\{t}"),
        )
      PointerUp(x, y, t) =>
        dispatch_any(
          ["pointerup"],
          @Ui.DomEventPayload::make(value="\{x},\{y},\{t}"),
        )
      PointerCancel =>
        dispatch_any(["pointercancel"], @Ui.DomEventPayload::make())
      Custom(name, args) => {
        let fmt_val = fn(v : @UiHostCore.HostPropValue) -> String {
          match v {
            Str(s) => s
            Num(n) => n.to_string()
            Bool(b) => b.to_string()
            Bytes(bs) => "bytes(\{bs.length()})"
          }
        }
        let value = match args.length() {
          0 => ""
          1 => fmt_val(args[0])
          _ => args.map(fmt_val).join(",")
        }
        let on_event = fn() {
          dispatch_any([name], @Ui.DomEventPayload::make(value~))
        }
        let on_event_synced = fn() { run_controlled_event(on_event) }
        match args.get(0) {
          Some(arg_val) =>
            if session.is_controlled_prop(live.kind, name) {
              let bare = strip_custom_key_prefix(name)
              let ck = "custom:" + bare
              if live.props.contains(ck) {
                lt.notify_controlled_change(
                  live,
                  ck,
                  CustomProp(bare, arg_val),
                  on_event_synced,
                )
              } else if live.props.contains(bare) {
                let actual_prop = match
                  @UiHostCore.decode_host_prop(bare, arg_val) {
                  Some(hp) => hp
                  None => CustomProp(bare, arg_val)
                }
                lt.notify_controlled_change(
                  live, bare, actual_prop, on_event_synced,
                )
              } else {
                match @UiHostCore.decode_host_prop(bare, arg_val) {
                  Some(hp) =>
                    lt.notify_controlled_change(live, bare, hp, on_event_synced)
                  None =>
                    lt.notify_controlled_change(
                      live,
                      ck,
                      CustomProp(bare, arg_val),
                      on_event_synced,
                    )
                }
              }
            } else if name == "change" ||
              name == "input" ||
              name == "edit" ||
              name == "select" {
              match match_controlled_prop_by_value(live, arg_val) {
                Some((key, actual_prop)) =>
                  lt.notify_controlled_change(
                    live, key, actual_prop, on_event_synced,
                  )
                None => on_event()
              }
            } else {
              on_event()
            }
          None => on_event()
        }
      }
    }
  }
  fn sync_node_listener(
    live : @UiHost.HostNode[Node],
    has_events : Bool,
  ) -> Unit {
    let needs_cb = has_events ||
      live.kind == Scroll ||
      live.kind == TextField ||
      live.kind == SearchField ||
      live.has_controlled_prop ||
      live.pan_recognizer is Some(_) ||
      live.kind == RefreshControl ||
      live.props.get("custom:zoom_enabled") is Some(CustomProp(_, Bool(true)))
    let has_cb = live.event_listener is Some(_)
    if live.has_events == has_events && has_cb == needs_cb {
      return
    }
    if has_cb && needs_cb {
      session.set_node_events(live.id, has_events)
      return
    }
    session.set_event_listener(
      live.id,
      has_events~,
      if needs_cb {
        Some(fn(ev) { dispatch_host_event(live, ev) })
      } else {
        None
      },
    )
  }
  let reconciler_host : @Reconciler.ReconcilerHost[
    @UiHost.HostNode[Node],
    UiNodeKind,
    NativeProp,
    @Ui.DomEventPayload,
  ] = @Reconciler.ReconcilerHost::make(
    begin_commit=fn() { session.begin_batch() },
    create=fn(kind) {
      let nkind = match kind {
        Root => @UiNative.NativeKind::VStack
        Widget(k) => k
      }
      let live = session.create_host_node(nkind)
      match nkind {
        Scroll | TextField | SearchField =>
          sync_node_listener(live, live.has_events)
        _ => ()
      }
      live
    },
    insert_before=fn(parent, child, anchor) {
      session.insert_before_nodes(parent, child, anchor)
    },
    remove=fn(parent, child) { session.remove_child_nodes(parent, child) },
    destroy=fn(live) { session.destroy_host_node(live) },
    set_prop=fn(live, key, prop) {
      session.set_prop_on_node(live, key, prop)
      if session.is_controlled_prop(live.kind, key) ||
        key == "pan_enabled" ||
        key == "pan_threshold" ||
        key == "pan_axis" ||
        key == "pan_capture" ||
        key == "pan_cancelable" ||
        key == "custom:zoom_enabled" {
        sync_node_listener(live, live.has_events)
      }
    },
    remove_prop=fn(live, key) {
      if key == "scroll_offset_x" || key == "scroll_offset_y" {
        // Removing a programmatic scroll target stops forcing the offset without
        // snapping the scroll view back to (0, 0).
        live.props.remove(key)
      } else {
        session.remove_prop_on_node(live, key)
      }
    },
    set_events=fn(live, events) {
      let has_ev = !events.is_empty()
      sync_node_listener(live, has_ev)
      let mut has_layout = false
      for ev in events {
        if ev.0 == "layout" {
          has_layout = true
          break
        }
      }
      if has_layout {
        session.set_layout_listener(
          live.id,
          Some(fn(rect) {
            if live.disposed || disposed.val {
              return
            }
            match live_tree_ref.val {
              Some(lt) =>
                ignore(
                  lt.dispatch_event(
                    live,
                    "layout",
                    @Ui.DomEventPayload::make(
                      value="\{rect.x},\{rect.y},\{rect.w},\{rect.h}",
                    ),
                  ),
                )
              None => deferred_layout_reports.push((live, rect))
            }
          }),
        )
      } else if live.layout_listener is Some(_) {
        session.set_layout_listener(live.id, None)
      }
    },
    blur=fn(live) { session.blur_host_node(live) },
    end_commit=fn() { session.end_batch() },
    is_controlled_prop=fn(kind, key) {
      match kind {
        Root => false
        Widget(k) => session.is_controlled_prop(k, key)
      }
    },
    is_virtual=fn(kind, _props, _dyn_props, _events) { kind == Root },
    node_id=fn(live) { live.id },
    will_unmount=fn(live) { session.will_retire_host_node(live) },
  )
  fn do_flush() -> Unit {
    if disposed.val {
      return
    }
    scheduled.val = false
    if flushing.val {
      needs_reflush.val = true
      return
    }
    match live_tree_ref.val {
      Some(lt) if !dirty.val && !needs_reflush.val => {
        if !effective_auto_flush &&
          (patches_dirty.val || lt.has_pending_patches()) {
          patches_dirty.val = false
          ignore(lt.flush_patches())
        } else {
          patches_dirty.val = false
        }
        return
      }
      _ => ()
    }
    flushing.val = true
    let mut passes = 0
    while passes < 32 {
      passes += 1
      needs_reflush.val = false
      dirty.val = false
      patches_dirty.val = false
      match tree_ref.val {
        Some(tree) => {
          session.mark_flush_start()
          let rendered = tree.render()
          let (spec, next_memo) = flatten_root_spec_memo(
            rendered,
            prev_spec_memo.val,
          )
          prev_spec_memo.val = Some(next_memo)
          match live_tree_ref.val {
            Some(lt) => {
              lt.reconcile(spec)
              if !effective_auto_flush {
                patches_dirty.val = false
                ignore(lt.flush_patches())
              }
            }
            None => {
              let lt = @Reconciler.LiveTree::mount(
                root_live,
                reconciler_host,
                spec,
                graph=dyn_graph,
                auto_flush=effective_auto_flush,
              )
              live_tree_ref.val = Some(lt)
              if !effective_auto_flush {
                patches_dirty.val = false
                ignore(lt.flush_patches())
              }
              if !deferred_layout_reports.is_empty() {
                let pending = deferred_layout_reports.copy()
                deferred_layout_reports.clear()
                for item in pending {
                  let (target_live, rect) = item
                  if !target_live.disposed {
                    ignore(
                      lt.dispatch_event(
                        target_live,
                        "layout",
                        @Ui.DomEventPayload::make(
                          value="\{rect.x},\{rect.y},\{rect.w},\{rect.h}",
                        ),
                      ),
                    )
                  }
                }
              }
            }
          }
        }
        None => ()
      }
      if !needs_reflush.val && !dirty.val && !patches_dirty.val {
        break
      }
    }
    flushing.val = false
    match on_flush {
      Some(cb) => cb()
      None => ()
    }
  }
  flush_ref.val = do_flush
  // Host-scheduled flush: a no-op when an explicit flush already ran since it
  // was scheduled, so hosts that also flush per frame do not render twice.
  fn scheduled_flush() -> Unit {
    if scheduled.val {
      do_flush()
    }
  }
  fn lookup_ref_live(name : String) -> @UiHost.HostNode[Node]? {
    match live_tree_ref.val {
      Some(lt) => lt.node_by_ref(name)
      None => None
    }
  }
  fn wire_runtime(rt : @Ui.RuntimeContext) -> Unit {
    rt.set_host_effect_handler(fn(kind, target, arg) {
      match on_host_effect {
        Some(handler) =>
          match handler(kind, target, arg) {
            Some(res) => return res
            None => ()
          }
        None => ()
      }
      session.run_host_effect_on_live(kind, lookup_ref_live(target), arg)
    })
    match on_runtime {
      Some(cb) => cb(rt)
      None => ()
    }
    rt.set_on_dirty(fn() {
      if disposed.val {
        return
      }
      dirty.val = true
      if flushing.val || in_send_depth.val > 0 {
        needs_reflush.val = true
        return
      }
      match effective_schedule_flush {
        Some(sched) =>
          if !scheduled.val {
            scheduled.val = true
            sched(scheduled_flush)
          }
        None => do_flush()
      }
    })
  }
  let initial_rt = @Ui.RuntimeContext::new(
    initial_url~,
    hydrated_state?,
    restore~,
    is_server~,
  )
  wire_runtime(initial_rt)
  if owns_session && !effective_auto_flush {
    dyn_graph.set_schedule_hook(
      Some(fn() {
        if disposed.val {
          return
        }
        patches_dirty.val = true
        if in_send_depth.val > 0 {
          needs_reflush.val = true
          return
        }
        if flushing.val {
          return
        }
        match effective_schedule_flush {
          Some(sched) =>
            if !scheduled.val {
              scheduled.val = true
              sched(scheduled_flush)
            }
          None => ()
        }
      }),
    )
  }
  let initial_tree = @Ui.MountedTree::mount(comp, props, initial_rt)
  let tree_box : Ref[@Ui.MountedTree[Model, Msg]] = Ref(initial_tree)
  tree_ref.val = Some(initial_tree)
  do_flush()
  {
    tree: tree_box,
    live_tree: live_tree_ref,
    session,
    send_fn: fn(msg : Msg) {
      if disposed.val {
        return
      }
      in_send_depth.val += 1
      tree_box.val.send(msg)
      if in_send_depth.val > 0 {
        in_send_depth.val -= 1
      }
      if in_send_depth.val == 0 && dirty.val && !disposed.val {
        match effective_schedule_flush {
          Some(sched) =>
            if !scheduled.val {
              scheduled.val = true
              sched(scheduled_flush)
            }
          None => do_flush()
        }
      }
    },
    flush_fn: do_flush,
    needs_flush_fn: fn() {
      !disposed.val &&
      (
        dirty.val ||
        patches_dirty.val ||
        scheduled.val ||
        (
          !effective_auto_flush &&
          (match live_tree_ref.val {
            Some(lt) => lt.has_pending_patches()
            None => false
          })
        )
      )
    },
    reload_fn: fn(state : Json) {
      if disposed.val {
        return
      }
      let prev_url = tree_box.val.runtime().current_url()
      tree_box.val.dispose()
      let next_rt = @Ui.RuntimeContext::new(
        initial_url=prev_url,
        hydrated_state=state,
        restore~,
        is_server~,
      )
      wire_runtime(next_rt)
      let next_tree = @Ui.MountedTree::mount(comp, props, next_rt)
      tree_box.val = next_tree
      tree_ref.val = Some(next_tree)
      prev_spec_memo.val = None
      dirty.val = true
      do_flush()
    },
    dispose_fn: fn() {
      if disposed.val {
        return
      }
      disposed.val = true
      match theme_owner.val {
        Some(owner) => {
          owner.dispose()
          theme_owner.val = None
        }
        None => ()
      }
      if owns_session && !effective_auto_flush {
        dyn_graph.set_schedule_hook(None)
      }
      match live_tree_ref.val {
        Some(lt) => {
          lt.dispose()
          live_tree_ref.val = None
        }
        None => ()
      }
      prev_spec_memo.val = None
      match on_dispose {
        Some(cb) => cb()
        None => ()
      }
      if owns_session {
        session.dispose()
      }
      tree_box.val.dispose()
    },
    app_override_dark,
    last_host_dark,
    theme_owner,
    disposed,
  }
}

///|
/// Mount a requirement-free `@Ui.UiComp` directly onto `@UiHost.HostOps[Node]`.
pub fn[Node, Props, Model, Msg] mount_root_host(
  host : @UiHost.HostOps[Node],
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  use_engine_layout~ : Bool = host.engine_layout,
  initial_url~ : String = "/",
  hydrated_state? : Json,
  graph? : @Reactive.Graph,
  auto_flush? : Bool,
  device? : @UiNative.DeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  design_hub? : @UiNative.DesignHub,
  profiler? : @Fabric.FrameProfiler,
  clock_us? : () -> Int64,
  setup_session? : (@UiHost.UiHostSession[Node]) -> Unit,
) -> MountedNativeRoot[Node, Model, Msg] {
  let effective_design : @TailwindTokens.DesignSystemSpec = match
    (design, design_hub) {
    (Some(d), _) => d
    (None, Some(dh)) => dh.active_design_system()
    (None, None) => @TailwindTokens.default_design_system()
  }
  let session = @UiHost.UiHostSession::new(
    host,
    use_engine_layout~,
    device?,
    design=effective_design,
    design_hub?,
    profiler?,
    clock_us?,
  )
  match setup_session {
    Some(f) => f(session)
    None => ()
  }
  mount_into_session_impl(
    session,
    session.root_node(),
    comp,
    props,
    schedule_flush=host.schedule_flush,
    initial_url~,
    hydrated_state?,
    graph?,
    auto_flush=auto_flush.unwrap_or(true),
    owns_session=true,
  )
}
