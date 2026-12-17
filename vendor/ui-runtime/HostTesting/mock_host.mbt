///|
priv struct MockNode {
  id : Int32
  kind : @UiHostCore.NativeKind
  mut parent : Int32?
  children : Array[Int32]
  props : Map[String, @UiHostCore.HostProp]
  mut listener : ((@UiHostCore.HostEvent) -> Unit)?
  mut destroyed : Bool
  mut pooled : Bool
  mut frame : @Taffy.Rect?
  mut scroll_content_size : (Double, Double)?
  mut scroll_offset : (Double, Double)
  mut front_child : Int32?
  mut popover_size : (Double, Double)?
}

///|
/// Headless in-memory native widget host implementing `HostOps[Int32]` for deterministic testing.
pub struct MockNativeHost {
  priv root_node_id : Int32
  priv mut next_id : Int32
  priv nodes : Map[Int32, MockNode]
  priv mut title : String
  priv mut clipboard : String
  priv mut last_shared_payload : String
  priv mut last_opened_url : String
  priv mut last_announcement : String
  priv mut last_status_bar : String
  priv mut vibrate_calls : Int32
  priv mut back_exit_calls : Int32
  priv mut focused : Int32?
  priv selections : Map[Int32, (Int32, Int32)]
  priv custom_views : Map[String, @UiHostCore.HostCustomViewSpec[Int32]]
  priv mut motion_ops : @HostDriverCore.HostMotionOps[Int32]?
  priv mut created : Int32
  priv mut destroyed : Int32
  priv mut recycled : Int32
  priv mut reused : Int32
  priv mut inserts : Int32
  priv mut prop_writes : Int32
  priv mut commits : Int32
  priv mut visual_patches : Int32
  priv mut measure_calls : Int32
  priv mut set_frame_calls : Int32
  priv frame_updates_by_node : Map[Int32, Int32]
  priv visuals : Map[Int32, @FabricStyle.NodeVisuals]
  priv tracked_states : Map[Int32, UInt32]
  priv echo_controlled : Bool
  priv mut recycling_enabled : Bool
  priv mut viewport_w : Double
  priv mut viewport_h : Double
  priv mut scale : Double
  priv titlebar_safe_left : Double
}

///|
/// Create a fresh `MockNativeHost` with root node id `0` and `engine_layout = true` by default.
/// Pass `echo_controlled=true` to simulate OS widgets that synchronously echo controlled events during `set_prop`.
/// Pass `recycle=true` to opt this mock host into session `ViewRecyclePool` view reuse.
pub fn MockNativeHost::new(
  echo_controlled~ : Bool = false,
  viewport_w~ : Double = 1280.0,
  viewport_h~ : Double = 820.0,
  scale~ : Double = 1.0,
  titlebar_safe_left~ : Double = 0.0,
  recycle~ : Bool = false,
) -> MockNativeHost {
  let nodes : Map[Int32, MockNode] = Map([])
  nodes[0] = {
    id: 0,
    kind: @UiHostCore.NativeKind::Root,
    parent: None,
    children: [],
    props: Map([]),
    listener: None,
    destroyed: false,
    pooled: false,
    frame: Some(@Taffy.Rect::new(x=0.0, y=0.0, w=viewport_w, h=viewport_h)),
    scroll_content_size: None,
    scroll_offset: (0.0, 0.0),
    front_child: None,
    popover_size: None,
  }
  {
    root_node_id: 0,
    next_id: 1,
    nodes,
    title: "",
    clipboard: "",
    last_shared_payload: "",
    last_opened_url: "",
    last_announcement: "",
    last_status_bar: "",
    vibrate_calls: 0,
    back_exit_calls: 0,
    focused: None,
    selections: Map([]),
    custom_views: Map([]),
    motion_ops: None,
    created: 0,
    destroyed: 0,
    recycled: 0,
    reused: 0,
    inserts: 0,
    prop_writes: 0,
    commits: 0,
    visual_patches: 0,
    measure_calls: 0,
    set_frame_calls: 0,
    frame_updates_by_node: Map([]),
    visuals: Map([]),
    tracked_states: Map([]),
    echo_controlled,
    recycling_enabled: recycle,
    viewport_w,
    viewport_h,
    scale,
    titlebar_safe_left,
  }
}

///|
/// Enable or disable OS view recycling (`should_recycle` / `prepare_for_recycle`) on `self`.
pub fn MockNativeHost::set_recycling_enabled(
  self : MockNativeHost,
  enabled : Bool,
) -> Unit {
  self.recycling_enabled = enabled
}

///|
/// Return the root container node ID (`0`).
pub fn MockNativeHost::root_id(self : MockNativeHost) -> Int32 {
  self.root_node_id
}

///|
/// Attach an optional compositor `MotionOps[Int32]` backend to `self` so
/// `host_ops()` / `host_ops_with()` delegates animations to it.
pub fn MockNativeHost::set_motion_ops(
  self : MockNativeHost,
  ops : @HostDriverCore.HostMotionOps[Int32]?,
) -> Unit {
  self.motion_ops = ops
}

///|
fn MockNativeHost::unlink(self : MockNativeHost, node_id : Int32) -> Unit {
  match self.nodes.get(node_id) {
    Some(n) =>
      match n.parent {
        Some(pid) => {
          match self.nodes.get(pid) {
            Some(parent_node) => {
              let mut found : Int32 = -1
              for i in 0..<parent_node.children.length() {
                if parent_node.children[i] == node_id {
                  found = i
                  break
                }
              }
              if found >= 0 {
                ignore(parent_node.children.remove(found))
              }
            }
            None => ()
          }
          n.parent = None
        }
        None => ()
      }
    None => ()
  }
}

///|
fn MockNativeHost::measure_mock_leaf(
  self : MockNativeHost,
  node_id : Int32,
  avail_w : Double?,
  _avail_h : Double?,
) -> (Double, Double) {
  match self.nodes.get(node_id) {
    None => (0.0, 0.0)
    Some(n) => {
      let font_size = match n.props.get("font_size") {
        Some(FontSize(sz)) if sz > 0.0 => sz
        _ =>
          match n.props.get("text_role") {
            Some(TextRole(r)) => r.default_font_size()
            _ => 13.0
          }
      }
      let pad = match n.props.get("padding") {
        Some(Padding(p)) => p
        _ => @UiHostCore.Insets::zero()
      }
      let char_w = font_size * 0.6
      let line_h = (font_size * 1.4).ceil()
      match n.props.get("chrome") {
        Some(Chrome(raw)) =>
          match @FabricStyle.decode_chrome_mode(raw) {
            Some(System(spec)) if spec.kind != GlassSurface => {
              let text = match n.props.get("title") {
                Some(Title(s)) => s
                _ =>
                  match n.props.get("text") {
                    Some(Text(s)) => s
                    _ => ""
                  }
              }
              let options : Array[String] = match n.props.get("items") {
                Some(Items(pairs)) => pairs.map(fn(p) { p.1 })
                _ => []
              }
              let sz = @FabricStyle.measure_system_control(
                MacOS,
                spec.kind,
                control_size=spec.control_size.unwrap_or(Regular),
                text~,
                options=options[:],
                max_width=avail_w.unwrap_or(0.0),
              )
              return (sz.width, sz.height)
            }
            _ => ()
          }
        _ => ()
      }
      match n.kind {
        Label | Heading(_) => {
          let text = match n.props.get("text") {
            Some(Text(s)) => s
            _ => ""
          }
          let w = text.length().to_double() * char_w + pad.left + pad.right
          let h = line_h + pad.top + pad.bottom
          (w, h)
        }
        Paragraph => {
          let text = match n.props.get("text") {
            Some(Text(s)) => s
            _ => ""
          }
          let natural_w = text.length().to_double() * char_w
          // Respect explicit NoWrap (rich_text wrap=NoWrap / truncate max_lines=1):
          // height stays single-line; width negotiation is the layout's job.
          let nowrap = match n.props.get("wrap") {
            Some(Wrap(NoWrap)) => true
            _ =>
              match self.visuals.get(node_id) {
                Some(v) => v.text.max_lines == 1
                None => false
              }
          }
          let content_avail : Double? = match avail_w {
            Some(aw) => {
              let inner = aw - pad.left - pad.right
              if inner > 0.0 {
                Some(inner)
              } else {
                None
              }
            }
            None => None
          }
          let (w, h) = if nowrap {
            // NoWrap: single-line height; width truncates to available
            // (mirrors flex min-width:0 + truncate rendering).
            match content_avail {
              Some(cw) => (natural_w.min(cw), line_h)
              None => (natural_w, line_h)
            }
          } else {
            match content_avail {
              Some(cw) if natural_w > cw => {
                let lines = (natural_w / cw).ceil().max(1.0)
                (cw, lines * line_h)
              }
              _ => (natural_w, line_h)
            }
          }
          (w + pad.left + pad.right, h + pad.top + pad.bottom)
        }
        Button | MenuButton => {
          let title = match n.props.get("title") {
            Some(Title(s)) => s
            _ => ""
          }
          let w = (title.length().to_double() * 8.0 + 24.0).max(44.0)
          (w, 28.0)
        }
        Popover => {
          let w = match n.props.get("anchor_width") {
            Some(AnchorWidth(aw)) if aw > 0.0 => aw
            _ => {
              let title = match n.props.get("title") {
                Some(Title(s)) => s
                _ => ""
              }
              (title.length().to_double() * 8.0 + 24.0).max(44.0)
            }
          }
          (w, 28.0)
        }
        Icon => (font_size, font_size)
        Image => (64.0, 64.0)
        RefreshControl =>
          match n.props.get("checked") {
            Some(Checked(true)) => (avail_w.unwrap_or(140.0), 36.0)
            _ => (0.0, 0.0)
          }
        TextField | SearchField => (180.0, 28.0)
        Checkbox => {
          let title = match n.props.get("title") {
            Some(Title(s)) => s
            _ => ""
          }
          (title.length().to_double() * 8.0 + 24.0, 22.0)
        }
        Switch => (44.0, 24.0)
        Segmented => {
          let count = match n.props.get("items") {
            Some(Items(xs)) if !xs.is_empty() => xs.length()
            _ => 1
          }
          (count.to_double() * 72.0, 28.0)
        }
        Slider => (140.0, 22.0)
        Progress => (140.0, 8.0)
        Divider =>
          match n.props.get("vertical") {
            Some(Vertical(true)) => (1.0, 16.0)
            _ => (16.0, 1.0)
          }
        _ => (0.0, 0.0)
      }
    }
  }
}

///|
/// Build a `HostOps[Int32]` capability table backed by this `MockNativeHost` (with `engine_layout = true`).
pub fn MockNativeHost::host_ops(
  self : MockNativeHost,
) -> @HostDriverCore.HostOps[Int32] {
  self.host_ops_with()
}

///|
pub let mock_surface_slot : @UiHostCore.SurfaceSlot[MockNativeHost] = @UiHostCore.SurfaceSlot::new(
  "mock",
)

///|
/// Canonical surface slot alias matching all real `Host*` packages (`@HostTesting.surface_slot`).
pub let surface_slot : @UiHostCore.SurfaceSlot[MockNativeHost] = mock_surface_slot

///|
/// Build a `HostOps[Int32]` capability table with optional custom `schedule_flush` / `schedule_frame` hooks.
pub fn MockNativeHost::host_ops_with(
  self : MockNativeHost,
  schedule_flush? : (() -> Unit) -> Unit,
  schedule_frame? : ((Double) -> Unit) -> Unit,
) -> @HostDriverCore.HostOps[Int32] {
  @HostDriverCore.HostOps::make(
    root_node=fn() { self.root_node_id },
    create_node=fn(kind) {
      let id = self.next_id
      self.next_id += 1
      self.created += 1
      self.nodes[id] = {
        id,
        kind,
        parent: None,
        children: [],
        props: Map([]),
        listener: None,
        destroyed: false,
        pooled: false,
        frame: None,
        scroll_content_size: None,
        scroll_offset: (0.0, 0.0),
        front_child: None,
        popover_size: None,
      }
      id
    },
    insert_before=fn(parent_id, child_id, before_id) {
      if before_id == Some(child_id) {
        return
      }
      self.inserts += 1
      self.unlink(child_id)
      match (self.nodes.get(parent_id), self.nodes.get(child_id)) {
        (Some(parent_node), Some(child_node)) => {
          let mut insert_idx = parent_node.children.length()
          match before_id {
            Some(anchor) =>
              for i in 0..<parent_node.children.length() {
                if parent_node.children[i] == anchor {
                  insert_idx = i
                  break
                }
              }
            None => ()
          }
          parent_node.children.insert(insert_idx, child_id)
          child_node.parent = Some(parent_id)
        }
        _ => ()
      }
    },
    detach_node=fn(node_id) { self.unlink(node_id) },
    destroy_node=fn(node_id) {
      match self.nodes.get(node_id) {
        Some(n) if !n.destroyed => {
          self.unlink(node_id)
          n.destroyed = true
          n.listener = None
          n.children.clear()
          if self.focused == Some(node_id) {
            self.focused = None
          }
          self.nodes.remove(node_id)
          self.visuals.remove(node_id)
          self.tracked_states.remove(node_id)
          self.destroyed += 1
        }
        _ => ()
      }
    },
    set_prop=fn(node_id, prop) {
      self.prop_writes += 1
      match self.nodes.get(node_id) {
        Some(n) => {
          n.props[prop.key()] = prop
          // Mirror direct animated prop writes into stored visuals without
          // bumping `visual_patches` so `visuals_of` stays coherent.
          match (self.visuals.get(node_id), prop) {
            (Some(vis), Opacity(v)) =>
              self.visuals[node_id] = {
                ..vis,
                view: { ..vis.view, opacity: v, },
              }
            (Some(vis), TranslateX(v)) => {
              let next_tr = { ..vis.view.transform, tx: v, }
              self.visuals[node_id] = {
                ..vis,
                view: { ..vis.view, transform: next_tr, transform_ops: [], },
                rare: vis.rare.map(fn(r) { { ..r, transform: next_tr, } }),
              }
            }
            (Some(vis), TranslateY(v)) => {
              let next_tr = { ..vis.view.transform, ty: v, }
              self.visuals[node_id] = {
                ..vis,
                view: { ..vis.view, transform: next_tr, transform_ops: [], },
                rare: vis.rare.map(fn(r) { { ..r, transform: next_tr, } }),
              }
            }
            (Some(vis), ScaleX(v)) => {
              let next_tr = { ..vis.view.transform, sx: v, }
              self.visuals[node_id] = {
                ..vis,
                view: { ..vis.view, transform: next_tr, transform_ops: [], },
                rare: vis.rare.map(fn(r) { { ..r, transform: next_tr, } }),
              }
            }
            (Some(vis), ScaleY(v)) => {
              let next_tr = { ..vis.view.transform, sy: v, }
              self.visuals[node_id] = {
                ..vis,
                view: { ..vis.view, transform: next_tr, transform_ops: [], },
                rare: vis.rare.map(fn(r) { { ..r, transform: next_tr, } }),
              }
            }
            _ => ()
          }
          if self.echo_controlled {
            match n.listener {
              Some(cb) =>
                match (n.kind, prop) {
                  (TextField | SearchField, Value(s)) => cb(Edit(s))
                  (Checkbox | Switch, Checked(b)) => cb(ChangeBool(b))
                  (Segmented, Selected(s)) => cb(ChangeStr(s))
                  (Slider, NumValue(v)) => cb(ChangeNum(v))
                  _ => ()
                }
              None => ()
            }
          }
        }
        None => ()
      }
    },
    set_listener=fn(node_id, listener) {
      match self.nodes.get(node_id) {
        Some(n) => n.listener = listener
        None => ()
      }
    },
    run_host_effect=fn(kind, target, arg) {
      match kind {
        "native_focus" =>
          match target {
            Some(id) if self.nodes.contains(id) => {
              self.focused = Some(id)
              "true"
            }
            _ => "false"
          }
        "native_blur" =>
          match target {
            Some(id) if self.focused == Some(id) => {
              self.focused = None
              "true"
            }
            _ => "false"
          }
        "copy_clipboard" => {
          self.clipboard = arg
          "ok"
        }
        "set_selection" =>
          match target {
            Some(id) if self.nodes.contains(id) => {
              let parts : Array[StringView] = []
              for p in arg.split(",") {
                parts.push(p)
              }
              if parts.length() == 2 {
                match
                  (
                    @UiHostCore.parse_double_wire(parts[0]),
                    @UiHostCore.parse_double_wire(parts[1]),
                  ) {
                  (Some(s), Some(e)) => {
                    self.selections[id] = (s.to_int(), e.to_int())
                    "true"
                  }
                  _ => "false"
                }
              } else {
                "false"
              }
            }
            _ => "false"
          }
        "clear_text" =>
          match target {
            Some(id) =>
              match self.nodes.get(id) {
                Some(n) => {
                  n.props["value"] = Value("")
                  self.emit(id, Edit(""))
                  "true"
                }
                None => "false"
              }
            None => "false"
          }
        "dismiss_keyboard" => {
          self.focused = None
          "true"
        }
        "open_url" => {
          self.last_opened_url = arg
          "true"
        }
        "native_share" => {
          self.last_shared_payload = arg
          "true"
        }
        "native_vibrate" => {
          self.vibrate_calls += 1
          "true"
        }
        "status_bar_style" => {
          self.last_status_bar = arg
          "true"
        }
        "accessibility_announce" => {
          self.last_announcement = arg
          "true"
        }
        "back_exit" => {
          self.back_exit_calls += 1
          "true"
        }
        _ => ""
      }
    },
    set_window_title=fn(title) { self.title = title },
    commit=fn() { self.commits += 1 },
    engine_layout=true,
    viewport_size=fn() { (self.viewport_w, self.viewport_h, self.scale) },
    titlebar_safe_insets=fn() {
      @UiHostCore.Insets::make(left=self.titlebar_safe_left)
    },
    measure_leaf=fn(node_id, avail_w, avail_h) {
      self.measure_calls += 1
      self.measure_mock_leaf(node_id, avail_w, avail_h)
    },
    set_frame=fn(node_id, x, y, w, h) {
      self.set_frame_calls += 1
      let prev = self.frame_updates_by_node.get(node_id).unwrap_or(0)
      self.frame_updates_by_node[node_id] = prev + 1
      match self.nodes.get(node_id) {
        Some(n) => n.frame = Some(@Taffy.Rect::new(x~, y~, w~, h~))
        None => ()
      }
    },
    set_scroll_content_size=fn(node_id, w, h) {
      match self.nodes.get(node_id) {
        Some(n) => n.scroll_content_size = Some((w, h))
        None => ()
      }
    },
    set_scroll_offset=fn(node_id, x, y) {
      match self.nodes.get(node_id) {
        Some(n) => n.scroll_offset = (x, y)
        None => ()
      }
    },
    bring_to_front=fn(parent_id, child_id) {
      match self.nodes.get(parent_id) {
        Some(n) => {
          n.front_child = Some(child_id)
          let mut found : Int32 = -1
          for i in 0..<n.children.length() {
            if n.children[i] == child_id {
              found = i
              break
            }
          }
          if found >= 0 && found < n.children.length() - 1 {
            ignore(n.children.remove(found))
            n.children.push(child_id)
          }
        }
        None => ()
      }
    },
    set_popover_frame=fn(node_id, w, h) {
      match self.nodes.get(node_id) {
        Some(n) => n.popover_size = Some((w, h))
        None => ()
      }
    },
    schedule_flush?,
    schedule_frame?,
    apply_visuals=fn(node_id, visuals, _patch) {
      self.visuals[node_id] = visuals
      self.visual_patches += 1
    },
    set_tracked_states=fn(node_id, mask) { self.tracked_states[node_id] = mask },
    custom_views=self.custom_views,
    motion?=self.motion_ops,
    should_recycle=fn(_kind, node_id) {
      self.recycling_enabled &&
      (match self.nodes.get(node_id) {
        Some(n) => !n.destroyed
        None => false
      })
    },
    prepare_for_recycle=fn(_kind, node_id) {
      match self.nodes.get(node_id) {
        Some(n) if !n.destroyed => {
          self.unlink(node_id)
          n.props.clear()
          n.listener = None
          n.frame = None
          n.scroll_content_size = None
          n.scroll_offset = (0.0, 0.0)
          n.front_child = None
          n.popover_size = None
          n.children.clear()
          if self.focused == Some(node_id) {
            self.focused = None
          }
          self.visuals.remove(node_id)
          self.tracked_states.remove(node_id)
          self.selections.remove(node_id)
          n.pooled = true
          self.recycled += 1
        }
        _ => ()
      }
    },
    on_reuse_recycled=fn(_kind, node_id) {
      match self.nodes.get(node_id) {
        Some(n) => {
          n.pooled = false
          self.reused += 1
        }
        None => ()
      }
    },
    surface=mock_surface_slot.pack(self),
  )
}

///|
/// Return the latest resolved `@FabricStyle.NodeVisuals` applied to `node_id`, if any.
pub fn MockNativeHost::visuals_of(
  self : MockNativeHost,
  node_id : Int32,
) -> @FabricStyle.NodeVisuals? {
  self.visuals.get(node_id)
}

///|
/// Return the latest pseudo-state tracking bitmask applied to `node_id` (`0U` if none).
pub fn MockNativeHost::tracked_states_of(
  self : MockNativeHost,
  node_id : Int32,
) -> UInt32 {
  self.tracked_states.get(node_id).unwrap_or(0U)
}

///|
/// Return the total number of `apply_visuals` patches delivered to this host.
pub fn MockNativeHost::visual_patch_count(self : MockNativeHost) -> Int32 {
  self.visual_patches
}

///|
/// Register a custom native widget spec (`define_view`) for `NativeKind::Custom(name)` on this mock host.
pub fn MockNativeHost::define_view(
  self : MockNativeHost,
  name : String,
  spec : @UiHostCore.HostCustomViewSpec[Int32],
) -> Unit {
  self.custom_views[name] = spec
}

///|
pub fn MockNativeHost::has_custom_view(
  self : MockNativeHost,
  name : String,
) -> Bool {
  self.custom_views.contains(name)
}

///|
pub fn MockNativeHost::custom_view_names(
  self : MockNativeHost,
) -> Array[String] {
  let names = self.custom_views.keys().collect()
  names.sort_by(String::lexical_compare)
  names
}

///|
pub impl @UiHostCore.NativeViewHost for MockNativeHost with fn define_view(
  self,
  name,
  spec,
) {
  self.define_view(name, spec)
}

///|
pub impl @UiHostCore.NativeViewHost for MockNativeHost with fn has_custom_view(
  self,
  name,
) {
  self.has_custom_view(name)
}

///|
pub impl @UiHostCore.NativeViewHost for MockNativeHost with fn custom_view_names(
  self,
) {
  self.custom_view_names()
}

///|
/// Allocate a fresh synthetic mock node ID for a custom view implementation registered via `define_view`.
pub fn MockNativeHost::alloc_custom_node(
  self : MockNativeHost,
  name : String,
) -> Int32 {
  let id = self.next_id
  self.next_id += 1
  self.created += 1
  self.nodes[id] = {
    id,
    kind: @UiHostCore.NativeKind::Custom(name),
    parent: None,
    children: [],
    props: Map([]),
    listener: None,
    destroyed: false,
    pooled: false,
    frame: None,
    scroll_content_size: None,
    scroll_offset: (0.0, 0.0),
    front_child: None,
    popover_size: None,
  }
  id
}

///|
/// Return the last layout frame assigned to `node_id` via `HostOps::set_frame`.
pub fn MockNativeHost::frame_of(
  self : MockNativeHost,
  node_id : Int32,
) -> @Taffy.Rect? {
  match self.nodes.get(node_id) {
    Some(n) => n.frame
    None => None
  }
}

///|
/// Return the last scroll document content `(width, height)` assigned to `node_id`.
pub fn MockNativeHost::scroll_content_size_of(
  self : MockNativeHost,
  node_id : Int32,
) -> (Double, Double)? {
  match self.nodes.get(node_id) {
    Some(n) => n.scroll_content_size
    None => None
  }
}

///|
/// Return the last programmatic scroll offset `(x, y)` assigned to `node_id`.
pub fn MockNativeHost::scroll_offset_of(
  self : MockNativeHost,
  node_id : Int32,
) -> (Double, Double) {
  match self.nodes.get(node_id) {
    Some(n) => n.scroll_offset
    None => (0.0, 0.0)
  }
}

///|
/// Return the child node ID most recently raised to the front of `parent_id`'s z-order (e.g., pinned sticky header).
pub fn MockNativeHost::front_child_of(
  self : MockNativeHost,
  parent_id : Int32,
) -> Int32? {
  match self.nodes.get(parent_id) {
    Some(n) => n.front_child
    None => None
  }
}

///|
/// Return the last popover panel `(width, height)` assigned to `node_id`.
pub fn MockNativeHost::popover_size_of(
  self : MockNativeHost,
  node_id : Int32,
) -> (Double, Double)? {
  match self.nodes.get(node_id) {
    Some(n) => n.popover_size
    None => None
  }
}

///|
/// Update the mock host's logical viewport dimensions and optional display scale factor.
/// Call `mounted.relayout()` afterward to recompute frames without re-rendering VNodes.
pub fn MockNativeHost::set_viewport(
  self : MockNativeHost,
  width : Double,
  height : Double,
  scale? : Double,
) -> Unit {
  self.viewport_w = width
  self.viewport_h = height
  match scale {
    Some(s) => self.scale = s
    None => ()
  }
  match self.nodes.get(self.root_node_id) {
    Some(root) =>
      root.frame = Some(@Taffy.Rect::new(x=0.0, y=0.0, w=width, h=height))
    None => ()
  }
}

///|
/// Return the number of currently live native widget nodes (excluding root `0` and pooled nodes).
pub fn MockNativeHost::live_node_count(self : MockNativeHost) -> Int32 {
  let mut count = 0
  for id, n in self.nodes {
    if id != self.root_node_id && !n.destroyed && !n.pooled {
      count += 1
    }
  }
  count
}

///|
/// Return the number of detached OS views currently sitting in the recycle pool.
pub fn MockNativeHost::pooled_count(self : MockNativeHost) -> Int32 {
  let mut count = 0
  for id, n in self.nodes {
    if id != self.root_node_id && !n.destroyed && n.pooled {
      count += 1
    }
  }
  count
}

///|
/// Total number of `prepare_for_recycle` calls recorded since construction (or last `reset_counters`).
pub fn MockNativeHost::recycled_count(self : MockNativeHost) -> Int32 {
  self.recycled
}

///|
/// Total number of `on_reuse_recycled` calls recorded since construction (or last `reset_counters`).
pub fn MockNativeHost::reused_count(self : MockNativeHost) -> Int32 {
  self.reused
}

///|
/// Find the first live node in tree order whose `TestId` prop matches `testid`.
pub fn MockNativeHost::node_by_testid(
  self : MockNativeHost,
  testid : String,
) -> Int32? {
  fn search(id : Int32) -> Int32? {
    match self.nodes.get(id) {
      Some(n) => {
        match n.props.get("testid") {
          Some(TestId(found)) if found == testid => return Some(id)
          _ => ()
        }
        for child_id in n.children {
          match search(child_id) {
            Some(hit) => return Some(hit)
            None => ()
          }
        }
        None
      }
      None => None
    }
  }
  search(self.root_node_id)
}

///|
/// Return the `NativeKind` of `node_id` if it is live.
pub fn MockNativeHost::kind_of(
  self : MockNativeHost,
  node_id : Int32,
) -> @UiHostCore.NativeKind? {
  match self.nodes.get(node_id) {
    Some(n) => Some(n.kind)
    None => None
  }
}

///|
/// Read the visible text of `node_id` (`Text`, `Title`, `Value`, or concatenated descendant text).
pub fn MockNativeHost::text_of(
  self : MockNativeHost,
  node_id : Int32,
) -> String {
  let buf = StringBuilder()
  fn collect(id : Int32) -> Unit {
    match self.nodes.get(id) {
      Some(n) => {
        match n.props.get("text") {
          Some(Text(s)) => buf.write_string(s)
          _ =>
            match n.props.get("title") {
              Some(Title(s)) => buf.write_string(s)
              _ =>
                match n.props.get("value") {
                  Some(Value(s)) => buf.write_string(s)
                  _ => ()
                }
            }
        }
        for child_id in n.children {
          collect(child_id)
        }
      }
      None => ()
    }
  }
  collect(node_id)
  buf.to_string()
}

///|
/// Read a typed `NativeProp` by its canonical slot key (e.g. `"text"`, `"value"`, `"checked"`, `"surface"`).
pub fn MockNativeHost::prop_of(
  self : MockNativeHost,
  node_id : Int32,
  key : String,
) -> @UiHostCore.HostProp? {
  match self.nodes.get(node_id) {
    Some(n) => n.props.get(key)
    None => None
  }
}

///|
/// Return a copy of `node_id`'s current ordered child IDs.
pub fn MockNativeHost::children_of(
  self : MockNativeHost,
  node_id : Int32,
) -> Array[Int32] {
  match self.nodes.get(node_id) {
    Some(n) => n.children.copy()
    None => []
  }
}

///|
/// Read the latest window title set via `HostOps::set_window_title`.
pub fn MockNativeHost::window_title(self : MockNativeHost) -> String {
  self.title
}

///|
/// Read the latest text copied via `"copy_clipboard"` host effect.
pub fn MockNativeHost::clipboard_text(self : MockNativeHost) -> String {
  self.clipboard
}

///|
/// Read the currently focused live node ID, if any.
pub fn MockNativeHost::focused_node(self : MockNativeHost) -> Int32? {
  self.focused
}

///|
/// Total number of `create_node` calls recorded since construction (or last `reset_counters`).
pub fn MockNativeHost::created_count(self : MockNativeHost) -> Int32 {
  self.created
}

///|
/// Total number of `destroy_node` calls recorded since construction (or last `reset_counters`).
pub fn MockNativeHost::destroyed_count(self : MockNativeHost) -> Int32 {
  self.destroyed
}

///|
/// Total number of `insert_before` calls recorded since construction (or last `reset_counters`).
pub fn MockNativeHost::insert_count(self : MockNativeHost) -> Int32 {
  self.inserts
}

///|
/// Total number of `set_prop` calls recorded since construction (or last `reset_counters`).
pub fn MockNativeHost::set_prop_count(self : MockNativeHost) -> Int32 {
  self.prop_writes
}

///|
/// Total number of `commit` calls recorded since construction (or last `reset_counters`).
pub fn MockNativeHost::commit_count(self : MockNativeHost) -> Int32 {
  self.commits
}

///|
/// Total number of `measure_leaf` calls recorded since construction (or last `reset_counters`).
pub fn MockNativeHost::measure_count(self : MockNativeHost) -> Int32 {
  self.measure_calls
}

///|
/// Total number of `set_frame` calls recorded since construction (or last `reset_counters`).
pub fn MockNativeHost::set_frame_count(self : MockNativeHost) -> Int32 {
  self.set_frame_calls
}

///|
/// Number of `set_frame` updates delivered specifically to `node_id` since construction (or last `reset_counters`).
pub fn MockNativeHost::frame_updates_of(
  self : MockNativeHost,
  node_id : Int32,
) -> Int32 {
  self.frame_updates_by_node.get(node_id).unwrap_or(0)
}

///|
/// Reset instrumentation counters (`created`, `destroyed`, `inserts`, `prop_writes`, `commits`, `visual_patches`, `measure_calls`, `set_frame_calls`, and per-node frame counts) to `0`.
pub fn MockNativeHost::reset_counters(self : MockNativeHost) -> Unit {
  self.created = 0
  self.destroyed = 0
  self.recycled = 0
  self.reused = 0
  self.inserts = 0
  self.prop_writes = 0
  self.commits = 0
  self.visual_patches = 0
  self.measure_calls = 0
  self.set_frame_calls = 0
  self.frame_updates_by_node.clear()
}

///|
fn prop_to_json(prop : @UiHostCore.HostProp) -> Json {
  match prop {
    Padding(i) => Json::string(i.encode())
    Spacing(v)
    | FlexGrow(v)
    | FlexShrink(v)
    | Width(v)
    | Height(v)
    | MinWidth(v)
    | MaxWidth(v)
    | MinHeight(v)
    | MaxHeight(v)
    | RowGap(v)
    | ColumnGap(v)
    | CornerRadius(v)
    | FontSize(v)
    | NumValue(v)
    | Min(v)
    | Max(v)
    | Step(v)
    | AnchorWidth(v)
    | Opacity(v)
    | TranslateX(v)
    | TranslateY(v)
    | ScaleX(v)
    | ScaleY(v)
    | PanThreshold(v)
    | PressedOpacity(v)
    | ScrollOffsetX(v)
    | ScrollOffsetY(v) => Json::number(v)
    Grow(b)
    | FillCross(b)
    | TitlebarSafeArea(b)
    | Vertical(b)
    | Horizontal(b)
    | Sticky(b)
    | Border(b)
    | Selectable(b)
    | Checked(b)
    | Indeterminate(b)
    | Open(b)
    | PanEnabled(b)
    | PanCapture(b)
    | PanCancelable(b)
    | HoverEnabled(b)
    | Disabled(b) => Json::boolean(b)
    Align(a) => Json::string(a.to_token())
    Justify(j) => Json::string(j.to_token())
    Wrap(w) => Json::string(w.to_token())
    GridColumns(ts) | GridRows(ts) =>
      Json::string(@UiHostCore.encode_grid_tracks(ts))
    Surface(s) | PressedSurface(s) | HoverSurface(s) =>
      Json::string(s.to_token())
    TextRole(r) => Json::string(r.to_token())
    FontWeight(w) => Json::string(w.to_token())
    Color(c) => Json::string(c.to_token())
    ImageSource(src) => Json::string(Show::to_string(src))
    ImageFit(fit) => Json::string(fit.to_token())
    PanAxis(a) => Json::string(a.to_token())
    CustomProp(_, v) =>
      match v {
        Str(s) => Json::string(s)
        Bool(b) => Json::boolean(b)
        Num(n) => Json::number(n)
        Bytes(bs) => Json::string("bytes(\{bs.length()})")
      }
    Chrome(s) => Json::string(s)
    ClassName(s)
    | Variant(s)
    | Text(s)
    | Title(s)
    | Value(s)
    | Selected(s)
    | Placeholder(s)
    | Symbol(s)
    | TestId(s)
    | Tooltip(s) => Json::string(s)
    Items(pairs) => {
      let arr : Array[Json] = Array(capacity=pairs.length())
      for p in pairs {
        arr.push(Json::array([Json::string(p.0), Json::string(p.1)]))
      }
      Json::array(arr)
    }
  }
}

///|
/// Produce a deterministic JSON snapshot of the entire live native widget tree and host state.
pub fn MockNativeHost::snapshot_json(self : MockNativeHost) -> Json {
  fn node_json(id : Int32) -> Json {
    match self.nodes.get(id) {
      Some(n) => {
        let prop_obj : Map[String, Json] = Map([])
        for k, v in n.props {
          prop_obj[k] = prop_to_json(v)
        }
        let kids : Array[Json] = Array(capacity=n.children.length())
        for cid in n.children {
          kids.push(node_json(cid))
        }
        let obj : Map[String, Json] = Map([])
        obj["id"] = Json::number(n.id.to_double())
        obj["kind"] = Json::string(n.kind.tag())
        obj["props"] = Json::object(prop_obj)
        obj["children"] = Json::array(kids)
        Json::object(obj)
      }
      None => Json::null()
    }
  }
  let root_obj : Map[String, Json] = Map([])
  root_obj["window_title"] = Json::string(self.title)
  root_obj["clipboard_text"] = Json::string(self.clipboard)
  root_obj["focused_node"] = match self.focused {
    Some(id) => Json::number(id.to_double())
    None => Json::null()
  }
  root_obj["tree"] = node_json(self.root_node_id)
  Json::object(root_obj)
}

///|
fn MockNativeHost::pointer_events_of(
  self : MockNativeHost,
  node_id : Int32,
) -> @FabricStyle.PointerEventsMode {
  match self.visuals.get(node_id) {
    Some(vis) => vis.view.pointer_events.unwrap_or(Auto)
    None => Auto
  }
}

///|
/// Enforce 4-mode `pointerEvents` (`Auto`, `None_`, `BoxNone`, `BoxOnly`) across
/// `node_id` and its ancestor chain.
fn MockNativeHost::pointer_events_allow(
  self : MockNativeHost,
  node_id : Int32,
) -> Bool {
  guard self.nodes.get(node_id) is Some(n) && !n.destroyed && !n.pooled else {
    return false
  }
  if !self.pointer_events_of(node_id).allows_self_hit() {
    return false
  }
  let mut cur = n.parent
  while cur is Some(pid) {
    if !self.pointer_events_of(pid).allows_children_hit() {
      return false
    }
    cur = match self.nodes.get(pid) {
      Some(pn) => pn.parent
      None => None
    }
  }
  true
}

///|
fn MockNativeHost::emit(
  self : MockNativeHost,
  node_id : Int32,
  event : @UiHostCore.HostEvent,
) -> Unit {
  match self.nodes.get(node_id) {
    Some(n) =>
      match n.listener {
        Some(cb) => cb(event)
        None => ()
      }
    None => ()
  }
}

///|
/// Simulate a user press/click on `node_id`.
pub fn MockNativeHost::click(self : MockNativeHost, node_id : Int32) -> Unit {
  if !self.pointer_events_allow(node_id) {
    return
  }
  self.emit(node_id, Press)
}

///|
/// Simulate a user typing `value` into a text/search input widget (mutates host state before firing `Edit`).
pub fn MockNativeHost::edit_text(
  self : MockNativeHost,
  node_id : Int32,
  value : String,
) -> Unit {
  match self.nodes.get(node_id) {
    Some(n) => {
      n.props["value"] = Value(value)
      self.emit(node_id, Edit(value))
    }
    None => ()
  }
}

///|
/// Simulate a user toggling a checkbox/switch widget to `checked` (mutates host state before firing `ChangeBool`).
pub fn MockNativeHost::toggle_bool(
  self : MockNativeHost,
  node_id : Int32,
  checked : Bool,
) -> Unit {
  match self.nodes.get(node_id) {
    Some(n) => {
      n.props["checked"] = Checked(checked)
      self.emit(node_id, ChangeBool(checked))
    }
    None => ()
  }
}

///|
/// Simulate selecting an option `item_id` on a `Segmented` control or `MenuButton`.
pub fn MockNativeHost::select_item(
  self : MockNativeHost,
  node_id : Int32,
  item_id : String,
) -> Unit {
  match self.nodes.get(node_id) {
    Some(n) => {
      if n.kind == @UiHostCore.NativeKind::Segmented {
        n.props["selected"] = Selected(item_id)
      }
      self.emit(node_id, ChangeStr(item_id))
    }
    None => ()
  }
}

///|
/// Simulate dragging a `Slider` widget to `value` (mutates host state before firing `ChangeNum`).
pub fn MockNativeHost::change_num(
  self : MockNativeHost,
  node_id : Int32,
  value : Double,
) -> Unit {
  match self.nodes.get(node_id) {
    Some(n) => {
      n.props["num_value"] = NumValue(value)
      self.emit(node_id, ChangeNum(value))
    }
    None => ()
  }
}

///|
/// Simulate dismissing an open `Popover` widget.
pub fn MockNativeHost::dismiss_popover(
  self : MockNativeHost,
  node_id : Int32,
) -> Unit {
  self.emit(node_id, Dismiss)
}

///|
/// Simulate pressing a keyboard key (e.g. `"Enter"`, `"Escape"`) on `node_id`.
pub fn MockNativeHost::press_key(
  self : MockNativeHost,
  node_id : Int32,
  key : String,
) -> Unit {
  self.emit(node_id, KeyDown(key))
}

///|
/// Simulate scrolling a `Scroll` widget to offset `(x, y)` (emits `NativeEvent::Scroll(x, y)`).
pub fn MockNativeHost::scroll_to(
  self : MockNativeHost,
  node_id : Int32,
  x : Double,
  y : Double,
) -> Unit {
  self.emit(node_id, Scroll(x, y))
}

///|
/// Simulate pointer hover enter (`true`) or leave (`false`) on `node_id`.
pub fn MockNativeHost::hover(
  self : MockNativeHost,
  node_id : Int32,
  entered : Bool,
) -> Unit {
  if entered && !self.pointer_events_allow(node_id) {
    return
  }
  self.emit(node_id, Hover(entered))
}

///|
/// Simulate native focus (`true`) or blur (`false`) on `node_id`.
pub fn MockNativeHost::focus(
  self : MockNativeHost,
  node_id : Int32,
  focused : Bool,
) -> Unit {
  if focused {
    self.focused = Some(node_id)
  } else if self.focused == Some(node_id) {
    self.focused = None
  }
  self.emit(node_id, Focus(focused))
}

///|
/// Simulate press-in on `node_id` (for `pressable`).
pub fn MockNativeHost::press_in(self : MockNativeHost, node_id : Int32) -> Unit {
  if !self.pointer_events_allow(node_id) {
    return
  }
  self.emit(node_id, PressIn)
}

///|
/// Simulate press-out on `node_id` (for `pressable`).
pub fn MockNativeHost::press_out(
  self : MockNativeHost,
  node_id : Int32,
) -> Unit {
  self.emit(node_id, PressOut)
}

///|
/// Simulate a pointer-down sample at `(x, y)` and timestamp `time_ms` on `node_id`.
pub fn MockNativeHost::pointer_down(
  self : MockNativeHost,
  node_id : Int32,
  x : Double,
  y : Double,
  time_ms~ : Double = 0.0,
) -> Unit {
  if !self.pointer_events_allow(node_id) {
    return
  }
  self.emit(node_id, PointerDown(x, y, time_ms))
}

///|
/// Simulate a pointer-move sample at `(x, y)` and timestamp `time_ms` on `node_id`.
pub fn MockNativeHost::pointer_move(
  self : MockNativeHost,
  node_id : Int32,
  x : Double,
  y : Double,
  time_ms~ : Double = 16.0,
) -> Unit {
  if !self.pointer_events_allow(node_id) {
    return
  }
  self.emit(node_id, PointerMove(x, y, time_ms))
}

///|
/// Simulate a pointer-up sample at `(x, y)` and timestamp `time_ms` on `node_id`.
pub fn MockNativeHost::pointer_up(
  self : MockNativeHost,
  node_id : Int32,
  x : Double,
  y : Double,
  time_ms~ : Double = 32.0,
) -> Unit {
  self.emit(node_id, PointerUp(x, y, time_ms))
}

///|
/// Simulate a pointer-cancel event on `node_id`.
pub fn MockNativeHost::pointer_cancel(
  self : MockNativeHost,
  node_id : Int32,
) -> Unit {
  self.emit(node_id, PointerCancel)
}

///|
/// Simulate a native pull-to-refresh event directly on a `RefreshControl` node.
pub fn MockNativeHost::trigger_refresh(
  self : MockNativeHost,
  node_id : Int32,
) -> Unit {
  self.emit(node_id, Refresh)
}

///|
/// Read the latest caret/selection `(start, end)` set via `set_selection` on `node_id`.
pub fn MockNativeHost::selection_of(
  self : MockNativeHost,
  node_id : Int32,
) -> (Int32, Int32)? {
  self.selections.get(node_id)
}

///|
/// Read the latest opacity value applied to `node_id` (defaults to `1.0`).
pub fn MockNativeHost::opacity_of(
  self : MockNativeHost,
  node_id : Int32,
) -> Double {
  match self.prop_of(node_id, "opacity") {
    Some(Opacity(v)) => v
    _ => 1.0
  }
}

///|
/// Read `(translate_x, translate_y, scale_x, scale_y)` applied to `node_id`.
pub fn MockNativeHost::transform_of(
  self : MockNativeHost,
  node_id : Int32,
) -> (Double, Double, Double, Double) {
  let tx = match self.prop_of(node_id, "translate_x") {
    Some(TranslateX(v)) => v
    _ => 0.0
  }
  let ty = match self.prop_of(node_id, "translate_y") {
    Some(TranslateY(v)) => v
    _ => 0.0
  }
  let sx = match self.prop_of(node_id, "scale_x") {
    Some(ScaleX(v)) => v
    _ => 1.0
  }
  let sy = match self.prop_of(node_id, "scale_y") {
    Some(ScaleY(v)) => v
    _ => 1.0
  }
  (tx, ty, sx, sy)
}

///|
/// Read the latest payload passed to `"native_share"`.
pub fn MockNativeHost::last_shared(self : MockNativeHost) -> String {
  self.last_shared_payload
}

///|
/// Read the latest URL passed to `"open_url"`.
pub fn MockNativeHost::last_opened_url(self : MockNativeHost) -> String {
  self.last_opened_url
}

///|
/// Read the latest accessibility announcement string.
pub fn MockNativeHost::last_announcement(self : MockNativeHost) -> String {
  self.last_announcement
}

///|
/// Read the latest status bar style token set via `"status_bar_style"`.
pub fn MockNativeHost::last_status_bar(self : MockNativeHost) -> String {
  self.last_status_bar
}

///|
/// Read the total number of `"native_vibrate"` calls recorded.
pub fn MockNativeHost::vibrate_count(self : MockNativeHost) -> Int32 {
  self.vibrate_calls
}

///|
/// Read the total number of `"back_exit"` calls recorded.
pub fn MockNativeHost::back_exit_count(self : MockNativeHost) -> Int32 {
  self.back_exit_calls
}
