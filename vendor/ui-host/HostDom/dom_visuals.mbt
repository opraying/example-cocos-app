///|
fn dom_rgba_css(c : @TailwindTokens.RgbaColor) -> String {
  if c.a() == 0 {
    return "transparent"
  }
  let alpha = c.a().to_double() / 255.0
  "rgba(\{c.r()}, \{c.g()}, \{c.b()}, \{alpha})"
}

///|
fn dom_border_side_css(
  width : Double,
  style_name : String,
  color_u32 : UInt32,
) -> String {
  if width > 0.0 {
    let bc = @TailwindTokens.RgbaColor::from_u32(color_u32)
    "\{width}px \{style_name} \{dom_rgba_css(bc)}"
  } else {
    "none"
  }
}

///|
fn DomNativeSurface::apply_visuals(
  self : DomNativeSurface,
  id : Int32,
  visuals : @FabricStyle.NodeVisuals,
  _patch : @FabricStyle.VisualPatch,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  let style = node.outer_el().as_any().get_prop("style")
  if @JsRuntime.is_nullish(style) {
    return
  }
  set_style_prop(style, "opacity", visuals.view.opacity.to_string())
  node.hidden = visuals.view.hidden
  if visuals.view.hidden {
    set_style_prop(style, "display", "none")
  } else {
    set_style_prop(style, "display", node.layout_display)
  }
  let tr = visuals.view.transform
  if tr.is_identity() {
    set_style_prop(style, "transform", "")
  } else {
    set_style_prop(
      style,
      "transform",
      "translate(\{tr.tx}px, \{tr.ty}px) scale(\{tr.sx}, \{tr.sy}) rotate(\{tr.rotate_deg}deg)",
    )
  }
  if self.motion_ops is None {
    set_style_prop(
      style,
      "animation",
      match visuals.animation {
        Some(a) => a
        None => ""
      },
    )
  }
  set_style_prop(
    style,
    "pointerEvents",
    match visuals.view.pointer_events {
      Some(pe) => pe.to_web_css()
      None => ""
    },
  )
  set_style_prop(
    style,
    "cursor",
    match visuals.view.cursor {
      Some(c) => c.to_css()
      None => ""
    },
  )
  set_style_prop(
    style,
    "touchAction",
    if visuals.view.touch_action.is_specified() {
      visuals.view.touch_action.to_css()
    } else {
      ""
    },
  )
  match visuals.chrome_mode {
    Styled => {
      set_style_prop(style, "appearance", "none")
      set_style_prop(style, "accentColor", "")
      set_style_prop(
        style,
        "backgroundColor",
        if visuals.view.background.a() > 0 {
          dom_rgba_css(visuals.view.background)
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "backgroundImage",
        match visuals.view.gradient {
          Some(g) => g.to_css()
          None => ""
        },
      )
      match visuals.view.corner_radii {
        Some(cr) =>
          set_style_prop(
            style,
            "borderRadius",
            "\{cr.tl}px \{cr.tr}px \{cr.br}px \{cr.bl}px",
          )
        None => set_style_prop(style, "borderRadius", "")
      }
      match visuals.view.border_sides {
        Some(bs) if bs.is_visible() => {
          let st = bs.style.name()
          set_style_prop(
            style,
            "borderTop",
            dom_border_side_css(bs.top_width, st, bs.top_color),
          )
          set_style_prop(
            style,
            "borderRight",
            dom_border_side_css(bs.right_width, st, bs.right_color),
          )
          set_style_prop(
            style,
            "borderBottom",
            dom_border_side_css(bs.bottom_width, st, bs.bottom_color),
          )
          set_style_prop(
            style,
            "borderLeft",
            dom_border_side_css(bs.left_width, st, bs.left_color),
          )
        }
        Some(_) => {
          set_style_prop(style, "borderTop", "none")
          set_style_prop(style, "borderRight", "none")
          set_style_prop(style, "borderBottom", "none")
          set_style_prop(style, "borderLeft", "none")
        }
        None => {
          set_style_prop(style, "borderTop", "")
          set_style_prop(style, "borderRight", "")
          set_style_prop(style, "borderBottom", "")
          set_style_prop(style, "borderLeft", "")
        }
      }
      set_style_prop(
        style,
        "boxShadow",
        if visuals.view.shadows.length() > 0 {
          @TailwindTokens.box_shadows_to_css(visuals.view.shadows[:])
        } else {
          ""
        },
      )
      match visuals.view.outline {
        Some(o) if o.is_visible() => {
          let oc = @TailwindTokens.RgbaColor::from_u32(o.color)
          set_style_prop(
            style,
            "outline",
            "\{o.width}px \{o.style.name()} \{dom_rgba_css(oc)}",
          )
          set_style_prop(style, "outlineOffset", "\{o.offset}px")
        }
        _ => {
          set_style_prop(style, "outline", "")
          set_style_prop(style, "outlineOffset", "")
        }
      }
      if node.kind != Scroll {
        set_style_prop(
          style,
          "overflow",
          if visuals.view.clips {
            "hidden"
          } else {
            ""
          },
        )
      } else {
        set_style_prop(style, "overflow", "")
      }
      set_style_prop(
        style,
        "color",
        if visuals.text.color_explicit {
          dom_rgba_css(visuals.text.color)
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "fontSize",
        if visuals.text.font_size > 0.0 {
          "\{visuals.text.font_size}px"
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "fontWeight",
        if visuals.text.font_weight > 0 {
          visuals.text.font_weight.to_string()
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "fontStyle",
        if visuals.text.italic {
          "italic"
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "fontFamily",
        match visuals.text.font_family {
          Some(f) if !f.is_empty() => dom_css_font_family(f)
          _ => ""
        },
      )
      set_style_prop(
        style,
        "lineHeight",
        if visuals.text.line_height > 0.0 {
          "\{visuals.text.line_height}px"
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "letterSpacing",
        if visuals.text.letter_spacing != 0.0 {
          "\{visuals.text.letter_spacing}px"
        } else {
          ""
        },
      )
      set_style_prop(
        style,
        "textAlign",
        match visuals.text.text_align {
          1 => "center"
          2 => "right"
          3 => "justify"
          _ => ""
        },
      )
      set_style_prop(
        style,
        "textDecoration",
        match visuals.text.text_decoration {
          1 => "underline"
          2 => "line-through"
          3 => "underline line-through"
          _ => ""
        },
      )
    }
    System(_) => {
      set_style_prop(style, "appearance", "auto")
      set_style_prop(style, "backgroundColor", "")
      set_style_prop(style, "backgroundImage", "")
      set_style_prop(style, "borderTop", "")
      set_style_prop(style, "borderRight", "")
      set_style_prop(style, "borderBottom", "")
      set_style_prop(style, "borderLeft", "")
      set_style_prop(style, "borderRadius", "")
      set_style_prop(style, "boxShadow", "")
      set_style_prop(style, "outline", "")
      set_style_prop(style, "outlineOffset", "")
      if node.kind != Scroll {
        set_style_prop(style, "overflow", "")
      }
      match visuals.system {
        Some(sys) => {
          match sys.tint_color {
            Some(tc) => set_style_prop(style, "accentColor", dom_rgba_css(tc))
            None => set_style_prop(style, "accentColor", "")
          }
          match sys.text_color {
            Some(tc) => set_style_prop(style, "color", dom_rgba_css(tc))
            None => set_style_prop(style, "color", "")
          }
          set_style_prop(
            style,
            "fontSize",
            if sys.font_size > 0.0 {
              "\{sys.font_size}px"
            } else {
              ""
            },
          )
          set_style_prop(
            style,
            "fontWeight",
            if sys.font_weight > 0 {
              sys.font_weight.to_string()
            } else {
              ""
            },
          )
        }
        None => {
          set_style_prop(style, "accentColor", "")
          set_style_prop(style, "color", "")
          set_style_prop(style, "fontSize", "")
          set_style_prop(style, "fontWeight", "")
        }
      }
    }
  }
}

///|
/// CSS for a font family: the generic families every host understands
/// (`sans`, `system`, `mono`, `serif`, `rounded`) become the theme's
/// stacks; anything else is a font name.
fn dom_css_font_family(family : String) -> String {
  match family {
    "sans" | "system" => "var(--uin-font-sans)"
    "mono" => "var(--uin-font-mono)"
    "serif" => "ui-serif, Georgia, serif"
    "rounded" => "ui-rounded, var(--uin-font-sans)"
    f => f
  }
}
