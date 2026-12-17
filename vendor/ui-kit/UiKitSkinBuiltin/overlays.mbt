///|
/// Builtin skin overlay tables (the `Shadcn` / `8bit` deltas on top of the
/// `UiKitSkinCore` base table).

///|
fn shadcn_parts() -> Map[String, String] {
  let parts : Map[String, String] = Map([])
  parts["card.root"] = "w-full flex-col gap-3 rounded-[6px] corner-round bg-card text-card-foreground border-(length:--border-w-card) border-border p-4 shadow-sm"
  let sh_btn_common = "inline-flex flex-row items-center justify-center gap-2 shrink-0 rounded-(--radius-control) corner-round focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"
  let sh_btn_sizes : Array[(String, String)] = [
    ("sm", "h-(--control-h-sm) px-3"),
    ("md", "h-(--control-h-md) px-4"),
  ]
  let sh_btn_variants : Array[(String, String)] = [
    (
      "primary", "bg-primary text-primary-foreground border-0 shadow-(--shadow-control) hover:opacity-90 active:opacity-80",
    ),
    (
      "secondary", "bg-secondary text-secondary-foreground border border-border shadow-(--shadow-control) hover:bg-hover active:bg-selection",
    ),
    (
      "outline", "bg-background text-foreground border border-border hover:bg-hover active:bg-selection",
    ),
    ("ghost", "bg-transparent text-foreground border-0 hover:bg-hover"),
    (
      "danger", "bg-destructive text-destructive-foreground border-0 shadow-(--shadow-control) hover:opacity-90 active:opacity-80",
    ),
    (
      "destructive", "bg-destructive text-destructive-foreground border-0 shadow-(--shadow-control) hover:opacity-90 active:opacity-80",
    ),
  ]
  for bs in sh_btn_sizes {
    let (sk, sc) = bs
    for bv in sh_btn_variants {
      let (vk, vc) = bv
      parts["button.root.\{vk}.\{sk}"] = "\{sh_btn_common} \{sc} \{vc}"
    }
  }
  parts["button.root"] = parts["button.root.primary.md"]
  parts["button.root.primary.lg"] = "h-(--control-h-lg) px-6 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-panel) corner-round bg-primary text-primary-foreground font-medium hover:opacity-90 focus-visible:ring-2 focus-visible:ring-ring active:opacity-75 disabled:opacity-50"
  parts["button.root.secondary.lg"] = "h-(--control-h-lg) px-6 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-panel) corner-round bg-secondary text-secondary-foreground border-(length:--border-w-control) border-border font-medium hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection disabled:opacity-50"
  parts["button.root.outline.lg"] = "h-(--control-h-lg) px-6 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-panel) corner-round bg-background border-(length:--border-w-control) border-border hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection disabled:opacity-50"
  parts["button.root.ghost.lg"] = "h-(--control-h-lg) px-6 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-panel) corner-round bg-transparent text-foreground font-medium hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection disabled:opacity-50"
  parts["button.root.danger.lg"] = "h-(--control-h-lg) px-6 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-panel) corner-round bg-destructive text-destructive-foreground font-medium hover:opacity-90 focus-visible:ring-2 focus-visible:ring-ring active:opacity-75 disabled:opacity-50"
  parts["button.root.destructive.lg"] = "h-(--control-h-lg) px-6 shrink-0 flex-row items-center justify-center gap-2 rounded-(--radius-panel) corner-round bg-destructive text-destructive-foreground font-medium hover:opacity-90 focus-visible:ring-2 focus-visible:ring-ring active:opacity-75 disabled:opacity-50"
  parts["button.label.primary.lg"] = "text-sm font-medium text-primary-foreground"
  parts["button.label.secondary.lg"] = "text-sm font-medium text-secondary-foreground"
  parts["button.label.outline.lg"] = "text-sm font-medium text-foreground"
  parts["button.label.ghost.lg"] = "text-sm font-medium text-foreground"
  parts["button.label.danger.lg"] = "text-sm font-bold text-destructive-foreground"
  parts["button.label.destructive.lg"] = "text-sm font-bold text-destructive-foreground"
  parts["callout.neutral"] = "w-full flex-col gap-1 rounded-(--radius-panel) corner-round border-(length:--border-w-control) border-border bg-card px-3.5 py-2.5"
  parts["callout.info"] = "w-full flex-col gap-1 rounded-(--radius-panel) corner-round border-(length:--border-w-control) border-info bg-info-soft px-3.5 py-2.5"
  parts["callout.success"] = "w-full flex-col gap-1 rounded-(--radius-panel) corner-round border-(length:--border-w-control) border-success bg-success-soft px-3.5 py-2.5"
  parts["callout.warning"] = "w-full flex-col gap-1 rounded-(--radius-panel) corner-round border-(length:--border-w-control) border-warning bg-warning-soft px-3.5 py-2.5"
  parts["callout.danger"] = "w-full flex-col gap-1 rounded-(--radius-panel) corner-round border-(length:--border-w-control) border-destructive bg-destructive-soft px-3.5 py-2.5"
  parts["field.single"] = "w-full h-9 px-3 justify-center rounded-(--radius-control) corner-round bg-field border-(length:--border-w-control) border-input text-sm text-foreground focus:border-primary focus:ring-1 focus:ring-ring"
  parts["field.multi"] = "w-full h-[72px] px-3 py-2 rounded-(--radius-control) corner-round bg-field border-(length:--border-w-control) border-input text-sm text-foreground focus:border-primary focus:ring-1 focus:ring-ring"
  parts["segment.track"] = "h-[30px] p-[3px] shrink-0 flex-row items-center gap-1 rounded-(--radius-control) corner-round border-(length:--border-w-control) border-border bg-elevated"
  parts["segment.root"] = "h-6 px-2.5 flex-row items-center justify-center gap-1 rounded-sm corner-round bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring checked:bg-card selected:bg-card disabled:opacity-40 transition-colors duration-150"
  parts["popover.panel"] = "flex-col gap-2 p-3 rounded-(--radius-panel) corner-round bg-card [backdrop-filter:var(--surface-backdrop)] border border-border shadow-md transition-all duration-200"
  parts["menu.panel"] = "min-w-[160px] flex-col gap-0.5 p-1 rounded-(--radius-panel) corner-round bg-card [backdrop-filter:var(--surface-backdrop)] border border-border shadow-md transition-all duration-200"
  parts["combobox.panel"] = "min-w-[200px] max-h-56 flex-col gap-0.5 p-1 rounded-(--radius-panel) corner-round bg-card [backdrop-filter:var(--surface-backdrop)] border border-border shadow-md transition-all duration-200"
  parts["toast.root"] = "w-full max-w-[360px] px-3 py-2 flex-col gap-1 rounded-(--radius-panel) corner-round bg-card [backdrop-filter:var(--surface-backdrop)] border border-border shadow-md transition-all duration-200"
  parts
}

///|
fn eightbit_parts() -> Map[String, String] {
  let parts : Map[String, String] = Map([])
  parts["card.root"] = "p-6 rounded-none corner-square bg-card text-card-foreground border-(length:--border-w-card) border-border shadow-(--shadow-card) flex flex-col gap-5 min-w-0 font-mono"
  let eb_btn_common = "inline-flex flex-row items-center justify-center gap-2 shrink-0 rounded-none corner-square focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50 font-mono"
  let eb_btn_sizes : Array[(String, String, String)] = [
    ("sm", "h-7 px-3", "text-xs"),
    ("md", "h-9 px-4", "text-sm"),
    ("lg", "h-(--control-h-lg) px-6", "text-sm"),
  ]
  let eb_btn_variants : Array[(String, String, String)] = [
    (
      "primary", "border border-border bg-primary text-primary-foreground shadow-(--shadow-control) hover:opacity-90 active:opacity-75",
      "text-primary-foreground",
    ),
    (
      "secondary", "border-(length:--border-w-control) border-border bg-secondary text-secondary-foreground shadow-(--shadow-control) hover:bg-hover active:bg-selection",
      "text-secondary-foreground",
    ),
    (
      "outline", "border-(length:--border-w-control) border-border bg-background text-foreground shadow-(--shadow-control) hover:bg-hover active:bg-selection",
      "text-foreground",
    ),
    (
      "ghost", "border-0 bg-transparent text-foreground hover:bg-hover active:bg-selection",
      "text-foreground",
    ),
    (
      "danger", "border border-border bg-destructive text-destructive-foreground shadow-(--shadow-control) hover:opacity-90 active:opacity-75",
      "text-destructive-foreground",
    ),
    (
      "destructive", "border border-border bg-destructive text-destructive-foreground shadow-(--shadow-control) hover:opacity-90 active:opacity-75",
      "text-destructive-foreground",
    ),
  ]
  for bs in eb_btn_sizes {
    let (sk, sc, lsz) = bs
    for bv in eb_btn_variants {
      let (vk, vc, fg) = bv
      parts["button.root.\{vk}.\{sk}"] = "\{eb_btn_common} \{sc} \{vc}"
      let lbl = "\{lsz} font-bold \{fg} font-mono"
      parts["button.label.\{vk}.\{sk}"] = lbl
      if sk == "md" {
        parts["button.label.\{vk}"] = lbl
      }
    }
  }
  parts["button.root"] = parts["button.root.primary.md"]
  parts["button.label"] = parts["button.label.primary"]
  parts["badge.root.neutral"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-none corner-square border border-border bg-secondary font-mono"
  parts["badge.root.secondary"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-none corner-square border border-border bg-secondary font-mono"
  parts["badge.root.outline"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-none corner-square border border-border bg-card font-mono"
  parts["badge.root.primary"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-none corner-square bg-primary font-mono"
  parts["badge.root.accent"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-none corner-square bg-primary font-mono"
  parts["badge.root.info"] = "h-6 px-2.5 shrink-0 flex-row items-center justify-center rounded-none corner-square bg-info font-mono"
  parts["badge.root.success"] = "h-6 px-2.5 shrink-0 flex-row items-center justify-center rounded-none corner-square bg-success font-mono"
  parts["badge.root.warning"] = "h-6 px-2.5 shrink-0 flex-row items-center justify-center rounded-none corner-square bg-warning font-mono"
  parts["badge.root.danger"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-none corner-square bg-destructive font-mono"
  parts["badge.root.destructive"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-none corner-square bg-destructive font-mono"
  parts["badge.label.neutral"] = "text-xs font-semibold text-secondary-foreground font-mono"
  parts["badge.label.secondary"] = "text-xs font-semibold text-secondary-foreground font-mono"
  parts["badge.label.outline"] = "text-xs font-semibold text-foreground font-mono"
  parts["badge.label.primary"] = "text-xs font-bold text-primary-foreground font-mono"
  parts["badge.label.accent"] = "text-xs font-bold text-primary-foreground font-mono"
  parts["badge.label.info"] = "text-xs font-bold text-info-foreground font-mono"
  parts["badge.label.success"] = "text-xs font-bold text-success-foreground font-mono"
  parts["badge.label.warning"] = "text-xs font-bold text-warning-foreground font-mono"
  parts["badge.label.danger"] = "text-xs font-bold text-destructive-foreground font-mono"
  parts["badge.label.destructive"] = "text-xs font-bold text-destructive-foreground font-mono"
  parts["field.single"] = "w-full h-9 px-3 justify-center rounded-none corner-square bg-field border-2 border-input text-sm text-foreground focus:border-primary focus:ring-1 focus:ring-ring font-mono"
  parts["field.multi"] = "w-full h-[72px] px-3 py-2 rounded-none corner-square bg-field border-2 border-input text-sm text-foreground focus:border-primary focus:ring-1 focus:ring-ring font-mono"
  parts["breadcrumb.item.idle"] = "h-6 px-1 flex-row items-center rounded-none corner-square bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection font-mono"
  parts["breadcrumb.label.current"] = "text-xs font-bold text-foreground font-mono"
  parts["breadcrumb.label.idle"] = "text-xs text-muted-foreground font-mono"
  parts["stepper.control"] = "rounded-none corner-square border-2 font-mono"
  parts["segment.track"] = "h-[30px] p-[3px] shrink-0 flex-row items-center gap-1 rounded-none corner-square border-2 border-border bg-panel font-mono"
  parts["segment.root"] = "h-6 px-2.5 flex-row items-center justify-center gap-1 rounded-none corner-square bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring checked:bg-card selected:bg-card disabled:opacity-40 font-mono transition-colors duration-150"
  parts["segment.label"] = "text-xs font-mono text-muted-foreground checked:font-bold checked:text-foreground selected:font-bold selected:text-foreground"
  parts["popover.panel"] = "flex-col gap-2 p-3 rounded-none corner-square border-2 border-border bg-card shadow-(--shadow-card) font-mono transition-all duration-200"
  parts["menu.panel"] = "min-w-[160px] flex-col gap-0.5 p-1 rounded-none corner-square border-2 border-border bg-card shadow-(--shadow-card) font-mono transition-all duration-200"
  parts["combobox.panel"] = "min-w-[200px] max-h-56 flex-col gap-0.5 p-1 rounded-none corner-square border-2 border-border bg-card shadow-(--shadow-card) font-mono transition-all duration-200"
  parts["tooltip.panel"] = "px-2.5 py-1.5 flex-row items-center rounded-none corner-square bg-elevated border-2 border-border shadow-(--shadow-control) font-mono"
  parts["callout.neutral"] = "w-full flex-col gap-1 rounded-none corner-square border-2 border-border bg-card px-3.5 py-2.5 font-mono"
  parts["callout.info"] = "w-full flex-col gap-1 rounded-none corner-square border-2 border-info bg-info-soft px-3.5 py-2.5 font-mono"
  parts["callout.success"] = "w-full flex-col gap-1 rounded-none corner-square border-2 border-success bg-success-soft px-3.5 py-2.5 font-mono"
  parts["callout.warning"] = "w-full flex-col gap-1 rounded-none corner-square border-2 border-warning bg-warning-soft px-3.5 py-2.5 font-mono"
  parts["callout.danger"] = "w-full flex-col gap-1 rounded-none corner-square border-2 border-destructive bg-destructive-soft px-3.5 py-2.5 font-mono"
  parts["toolbar.root"] = "w-full h-9 shrink-0 flex-row items-center gap-2 px-3 bg-card font-mono"
  parts["tool.button"] = "h-6 px-2 flex-row items-center justify-center gap-1 rounded-none corner-square bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection checked:bg-selection checked:hover:bg-selection disabled:opacity-40 font-mono"
  parts["otp.slot"] = "w-9 h-10 items-center justify-center rounded-none corner-square bg-card border-2 border-border text-center text-sm font-mono font-bold text-foreground focus:border-primary"
  parts["calendar.root"] = "w-[264px] flex-col gap-2 p-3 rounded-none corner-square bg-card border-2 border-border shadow-(--shadow-card) font-mono"
  parts["tabs.track"] = "inline-flex flex-row items-center gap-1 p-1 rounded-none corner-square border-2 border-border-soft bg-panel font-mono"
  parts["tab.root"] = "h-8 px-3.5 flex-row items-center justify-center bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-card selected:bg-card selected:shadow-xs disabled:opacity-40 rounded-none corner-square font-mono transition-colors duration-150"
  parts["tab.label"] = "text-xs font-medium text-muted-foreground selected:font-semibold selected:text-foreground font-mono"
  parts["dialog.panel"] = "w-full max-w-md p-6 rounded-none corner-square bg-popover text-popover-foreground border-2 border-border shadow-(--shadow-card) flex flex-col gap-4 font-mono transition-all duration-200"
  parts["sheet.panel"] = "flex-col gap-3 p-(--card-pad) bg-card rounded-none corner-square border-2 border-border shadow-(--shadow-card) font-mono transition-all duration-200"
  parts["toast.root"] = "w-full max-w-[360px] px-3 py-2 flex-col gap-1 rounded-none corner-square bg-card border-2 border-border shadow-(--shadow-card) font-mono transition-all duration-200"
  parts["kbd.root"] = "h-6 px-2 flex-row items-center justify-center rounded-none corner-square border-2 border-border bg-panel font-mono"
  parts["accordion.trigger"] = "w-full h-10 px-3.5 flex-row items-center justify-between rounded-none corner-square bg-elevated border-2 border-border hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring font-mono transition-colors duration-150"
  parts
}
