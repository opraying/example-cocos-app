///|
/// Target OS platform for canonical HIG / Material / GTK / Fluent intrinsic control metrics.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum SystemPlatform {
  MacOS
  IOS
  Android
  Linux
  Windows
  Web
}

///|
/// Return the canonical HIG / Material / GTK / Fluent intrinsic size for an OS-native system control.
/// Shared single source of truth across `opraying/fabric`, `opraying/ui-native`, and `holt`.
pub fn measure_system_control(
  platform : SystemPlatform,
  kind : SystemWidgetKind,
  control_size~ : ControlSize = Regular,
  text~ : StringView = "",
  options~ : ArrayView[String] = [],
  max_width~ : Double = 0.0,
) -> @Taffy.Size {
  let scale = match control_size {
    Mini => 0.78
    Small => 0.88
    Regular => 1.0
    Large => 1.15
  }
  let (raw_w, raw_h) = match kind {
    Switch =>
      match platform {
        MacOS => (38.0 * scale, 22.0 * scale)
        IOS => (51.0 * scale, 31.0 * scale)
        Android => (52.0 * scale, 32.0 * scale)
        Linux => (46.0 * scale, 26.0 * scale)
        Windows | Web => (44.0 * scale, 20.0 * scale)
      }
    Button(_) => {
      let base_h = match platform {
        MacOS => 28.0
        IOS => 36.0
        Android => 40.0
        Linux => 32.0
        Windows | Web => 28.0
      }
      let w = ((text.length().to_double() * 7.8 + 26.0) * scale).max(
        48.0 * scale,
      )
      (w, base_h * scale)
    }
    Slider => {
      let h = match platform {
        MacOS => 24.0
        IOS => 30.0
        Android => 36.0
        _ => 24.0
      }
      (160.0, h * scale)
    }
    Checkbox | Radio => {
      let base_h = match platform {
        MacOS => 20.0
        IOS => 28.0
        Android => 32.0
        _ => 22.0
      }
      let w = ((text.length().to_double() * 7.5 + 26.0) * scale).max(
        24.0 * scale,
      )
      (w, base_h * scale)
    }
    SearchField => {
      let base_h = match platform {
        MacOS => 26.0
        IOS => 36.0
        Android => 40.0
        _ => 28.0
      }
      (180.0, base_h * scale)
    }
    PopUp => {
      let mut longest = text.length()
      for opt in options {
        if opt.length() > longest {
          longest = opt.length()
        }
      }
      let base_h = match platform {
        MacOS => 26.0
        IOS => 34.0
        Android => 40.0
        _ => 28.0
      }
      let w = ((longest.to_double() * 7.8 + 36.0) * scale).max(88.0 * scale)
      (w, base_h * scale)
    }
    Segmented => {
      let mut sum = 0.0
      for opt in options {
        sum += opt.length().to_double() * 7.8 + 22.0
      }
      let base_h = match platform {
        MacOS => 26.0
        IOS => 32.0
        Android => 36.0
        _ => 26.0
      }
      let w = (sum * scale).max(120.0 * scale)
      (w, base_h * scale)
    }
    Stepper =>
      match platform {
        MacOS => (19.0 * scale, 24.0 * scale)
        IOS => (94.0 * scale, 32.0 * scale)
        _ => (96.0 * scale, 30.0 * scale)
      }
    Progress =>
      match platform {
        IOS | Android => (160.0, 4.0)
        _ => (160.0, 6.0)
      }
    DatePicker =>
      match platform {
        MacOS => (132.0 * scale, 26.0 * scale)
        IOS => (140.0 * scale, 34.0 * scale)
        _ => (136.0 * scale, 28.0 * scale)
      }
    ColorWell =>
      match platform {
        MacOS => (44.0 * scale, 24.0 * scale)
        IOS => (44.0 * scale, 32.0 * scale)
        _ => (44.0 * scale, 26.0 * scale)
      }
    GlassSurface => (0.0, 0.0)
  }
  let w = if max_width > 0.0 && raw_w > max_width { max_width } else { raw_w }
  @Taffy.Size::new(width=w.ceil(), height=raw_h.ceil())
}

///|
/// Return `true` when a layout-only container node has no visual paint, no event handlers,
/// and no tracked interactive pseudo-states, allowing view-flattening elision.
pub fn can_elide_view(
  visuals : NodeVisuals,
  has_events~ : Bool = false,
  tracked_states~ : UInt32 = 0U,
) -> Bool {
  visuals.chrome_mode == ChromeMode::Styled &&
  visuals.view.is_visually_empty() &&
  !has_events &&
  tracked_states == 0U
}

///|
/// Compile `class_str` through this engine's cached `@Tailwind.TailwindCompiler`
/// so hosts share a single design-system-aware class compilation cache.
pub fn StyleEngine::compile(
  self : StyleEngine,
  class_str : StringView,
) -> @Tailwind.CompiledClassList {
  self.compiler.compile(class_str)
}
