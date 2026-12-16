/// - **Overlay**: builder-values — Default consumer-neutral component-part Tailwind class recipes.

///|
/// Return the default component-part Tailwind v4 class recipe map.
pub fn default_design_parts() -> Map[String, String] {
  Map([
    // Select
    (
      "select.trigger", "h-(--control-h-sm) min-w-[140] px-2.5 flex-row items-center justify-between gap-2 rounded-(--radius-control) corner-continuous bg-field border-(length:--border-w-control) border-input hover:bg-hover focus:border-primary",
    ),
    ("select.triggerText", "text-xs text-foreground"),
    ("select.triggerTextPlaceholder", "text-xs text-muted-foreground"),
    (
      "select.panel", "w-[200] flex-col gap-1 p-1 rounded-(--radius-panel) corner-continuous bg-card border-(length:--border-w-card) border-border shadow-(--shadow-card)",
    ),
    (
      "select.option", "w-full h-(--control-h-sm) px-2 flex-row items-center rounded-(--radius-control) bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring selected:bg-selection disabled:opacity-40",
    ),
    ("select.optionText", "text-xs text-foreground"),
    ("select.optionTextSelected", "text-xs font-bold text-foreground"),

    // Card
    (
      "card.root", "w-full flex-col gap-3 rounded-(--radius-card) corner-continuous bg-card text-card-foreground border-(length:--border-w-card) border-border p-(--card-pad) shadow-(--shadow-card)",
    ),
    ("card.header", "w-full flex-col gap-1"),
    ("card.title", "text-lg font-semibold text-foreground"),
    ("card.description", "text-xs text-muted-foreground"),
    ("card.content", "w-full flex-col gap-2"),
    ("card.footer", "w-full flex-row items-center gap-2 pt-1"),

    // Button (sm / md + semantic variants)
    (
      "button.root.primary.sm", "h-(--control-h-sm) px-3 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-primary text-primary-foreground shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-45",
    ),
    (
      "button.root.secondary.sm", "h-(--control-h-sm) px-3 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-secondary text-secondary-foreground border-(length:--border-w-control) border-border shadow-(--shadow-control) hover:bg-hover hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:bg-selection active:shadow-(--shadow-control-pressed) disabled:opacity-45",
    ),
    (
      "button.root.outline.sm", "h-(--control-h-sm) px-3 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-transparent text-foreground border-(length:--border-w-control) border-border hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection disabled:opacity-45",
    ),
    (
      "button.root.ghost.sm", "h-(--control-h-sm) px-3 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-transparent text-foreground hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection disabled:opacity-45",
    ),
    (
      "button.root.danger.sm", "h-(--control-h-sm) px-3 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-destructive text-destructive-foreground shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-45",
    ),
    (
      "button.root.destructive.sm", "h-(--control-h-sm) px-3 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-destructive text-destructive-foreground shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-45",
    ),
    (
      "button.root.success.sm", "h-(--control-h-sm) px-3 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-success text-success-foreground shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-45",
    ),
    (
      "button.root.warning.sm", "h-(--control-h-sm) px-3 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-warning text-warning-foreground shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-45",
    ),
    (
      "button.root.info.sm", "h-(--control-h-sm) px-3 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-info text-info-foreground shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-45",
    ),
    (
      "button.root.primary.md", "h-(--control-h-md) px-4 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-primary text-primary-foreground font-medium shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-50",
    ),
    (
      "button.root.secondary.md", "h-(--control-h-md) px-4 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-secondary text-secondary-foreground border-(length:--border-w-control) border-border font-medium shadow-(--shadow-control) hover:bg-hover hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:bg-selection active:shadow-(--shadow-control-pressed) disabled:opacity-50",
    ),
    (
      "button.root.outline.md", "h-(--control-h-md) px-4 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-transparent text-foreground border-(length:--border-w-control) border-border font-medium hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection disabled:opacity-50",
    ),
    (
      "button.root.ghost.md", "h-(--control-h-md) px-4 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-transparent text-foreground font-medium hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection disabled:opacity-50",
    ),
    (
      "button.root.danger.md", "h-(--control-h-md) px-4 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-destructive text-destructive-foreground font-medium shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-50",
    ),
    (
      "button.root.destructive.md", "h-(--control-h-md) px-4 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-destructive text-destructive-foreground font-medium shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-50",
    ),
    (
      "button.root.success.md", "h-(--control-h-md) px-4 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-success text-success-foreground font-medium shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-50",
    ),
    (
      "button.root.warning.md", "h-(--control-h-md) px-4 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-warning text-warning-foreground font-medium shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-50",
    ),
    (
      "button.root.info.md", "h-(--control-h-md) px-4 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-info text-info-foreground font-medium shadow-(--shadow-control) hover:opacity-90 hover:shadow-(--shadow-control-hover) focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 active:shadow-(--shadow-control-pressed) disabled:opacity-50",
    ),
    (
      "button.root", "h-(--control-h-md) px-4 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-control) corner-continuous bg-primary text-primary-foreground font-medium shadow-(--shadow-control) hover:opacity-90 focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 disabled:opacity-50",
    ),
    ("button.label.primary", "text-xs font-semibold text-primary-foreground"),
    (
      "button.label.secondary", "text-xs font-semibold text-secondary-foreground",
    ),
    ("button.label.ghost", "text-xs font-semibold text-foreground"),
    ("button.label.danger", "text-xs font-semibold text-destructive-foreground"),
    (
      "button.label.destructive", "text-xs font-semibold text-destructive-foreground",
    ),
    ("button.label.success", "text-xs font-semibold text-success-foreground"),
    ("button.label.warning", "text-xs font-semibold text-warning-foreground"),
    ("button.label.info", "text-xs font-semibold text-info-foreground"),
    ("button.label.outline", "text-xs font-semibold text-foreground"),
    ("button.label", "text-xs font-semibold text-primary-foreground"),

    // Switch & Checkbox
    ("switch.root", "flex-row items-center gap-2"),
    (
      "switch.control", "shrink-0 flex-row items-center cursor-pointer disabled:opacity-40",
    ),
    (
      "switch.track", "w-[40] h-[24] p-[2] shrink-0 flex-row items-center rounded-full bg-raised checked:bg-primary hover:opacity-90 focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 disabled:opacity-40",
    ),
    ("switch.thumb", "w-[20] h-[20] rounded-full bg-card shadow-sm"),
    (
      "checkbox.root", "flex-row items-center gap-2.5 bg-transparent disabled:opacity-40",
    ),
    (
      "checkbox.control", "shrink-0 flex-row items-center cursor-pointer disabled:opacity-40",
    ),
    (
      "checkbox.indicator", "w-[16] h-[16] shrink-0 flex-row items-center justify-center rounded-[4] border-(length:--border-w-control) border-input bg-field checked:bg-primary checked:border-primary hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-40",
    ),
    ("checkbox.mark", "text-[10px] font-bold text-primary-foreground"),

    // Slider & Stepper
    (
      "slider.root", "relative h-[24] w-full shrink-0 flex-row items-center rounded-full focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-40",
    ),
    (
      "slider.track", "w-full h-[6] flex-row items-center rounded-full bg-elevated border-(length:--border-w-control) border-border overflow-visible",
    ),
    ("slider.indicator", "flex-1 h-full relative flex-row items-center"),
    ("slider.range", "h-full rounded-full bg-primary"),
    (
      "slider.thumb", "w-[16] h-[16] rounded-full bg-card border-[2] border-primary shadow-sm",
    ),
    ("stepper.root", "flex-row items-center gap-2"),
    (
      "stepper.control", "inline-flex flex-row items-center rounded-(--radius-control) corner-continuous border-(length:--border-w-control) border-input bg-field overflow-hidden",
    ),
    (
      "stepper.button", "w-[28] h-(--control-h-sm) shrink-0 flex-row items-center justify-center bg-elevated hover:bg-hover active:bg-selection disabled:opacity-40",
    ),
    (
      "stepper.valueBox", "min-w-[40] h-(--control-h-sm) px-2 border-x border-border bg-card flex-row items-center justify-center",
    ),
    ("stepper.valueText", "text-xs font-mono font-bold text-foreground"),

    // Separator & Badge & Progress
    ("separator.root", "h-[1] w-full shrink-0 bg-border-soft"),
    ("separator.vertical", "w-[1] h-full shrink-0 bg-border-soft"),
    (
      "badge.root", "h-[24] px-2.5 flex-row items-center justify-center gap-1.5 rounded-full border border-border bg-secondary",
    ),
    (
      "badge.root.neutral", "h-[24] px-2.5 flex-row items-center justify-center gap-1.5 rounded-full border border-border bg-secondary",
    ),
    (
      "badge.root.secondary", "h-[24] px-2.5 flex-row items-center justify-center gap-1.5 rounded-full border border-border bg-secondary",
    ),
    (
      "badge.root.outline", "h-[24] px-2.5 flex-row items-center justify-center gap-1.5 rounded-full border border-border bg-card",
    ),
    (
      "badge.root.primary", "h-[24] px-2.5 flex-row items-center justify-center gap-1.5 rounded-full bg-primary shadow-2xs",
    ),
    (
      "badge.root.accent", "h-[24] px-2.5 flex-row items-center justify-center gap-1.5 rounded-full bg-primary shadow-2xs",
    ),
    (
      "badge.root.danger", "h-[24] px-2.5 flex-row items-center justify-center gap-1.5 rounded-full bg-destructive shadow-2xs",
    ),
    (
      "badge.root.destructive", "h-[24] px-2.5 flex-row items-center justify-center gap-1.5 rounded-full bg-destructive shadow-2xs",
    ),
    ("badge.label", "text-xs font-semibold text-secondary-foreground"),
    ("badge.label.primary", "text-xs font-semibold text-primary-foreground"),
    ("badge.label.accent", "text-xs font-semibold text-primary-foreground"),
    ("badge.label.danger", "text-xs font-semibold text-destructive-foreground"),
    ("progress.root", "w-full flex-col gap-1"),
    (
      "progress.track", "w-full h-[6] flex-row overflow-hidden rounded-full bg-elevated border border-border-soft",
    ),
    ("progress.indicator", "h-full rounded-full bg-primary"),
    ("progress.label", "text-xs text-muted-foreground"),

    // Radio & Chip & Input & Search
    ("radio.root", "flex-col gap-2"),
    ("radio.option", "flex-row items-center gap-2.5 bg-transparent py-0.5"),
    (
      "radio.control", "w-[16] h-[16] shrink-0 flex-row items-center justify-center rounded-full border-[2] border-input bg-field checked:border-primary hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-40",
    ),
    ("radio.dot", "w-[8] h-[8] rounded-full bg-primary"),
    (
      "chip.root", "h-(--control-h-sm) px-3 shrink-0 flex-row items-center justify-center rounded-full border-(length:--border-w-control) border-border bg-elevated hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection checked:bg-primary checked:border-primary disabled:opacity-40",
    ),
    ("chip.label", "text-xs font-medium text-foreground"),
    ("chip.labelOn", "text-xs font-bold text-primary-foreground"),
    (
      "input.root", "flex h-9 w-full rounded-(--radius-control) corner-continuous border-(length:--border-w-control) border-input bg-field px-3 text-sm text-foreground shadow-(--shadow-field) focus:outline-none focus:border-primary focus:shadow-(--shadow-field-focus) disabled:opacity-50",
    ),
    (
      "search.field", "flex-1 h-(--control-h-sm) min-w-0 px-2.5 flex-row items-center rounded-(--radius-control) corner-continuous bg-field border-(length:--border-w-control) border-input text-xs text-foreground focus:border-primary",
    ),
    (
      "tabs.track", "inline-flex flex-row items-center gap-1 p-1 rounded-(--radius-control) border-(length:--border-w-control) border-border-soft bg-panel",
    ),
    (
      "tab.root", "h-8 px-3.5 flex-row items-center justify-center rounded-(--radius-control) bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-card selected:bg-card selected:shadow-xs disabled:opacity-40",
    ),
    (
      "tab.label", "text-xs font-medium text-muted-foreground selected:font-semibold selected:text-foreground",
    ),
    (
      "dialog.panel", "min-w-[320] max-w-[480] flex-col gap-3 p-(--card-pad) rounded-(--radius-card) corner-continuous bg-card border-(length:--border-w-card) border-border shadow-(--shadow-card)",
    ),
    ("dialog.backdrop", "bg-[#00000066]"),
  ])
}
