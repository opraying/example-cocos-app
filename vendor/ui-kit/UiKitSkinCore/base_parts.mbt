///|
/// Default base part table (Component Authoring Spec §3.7 v2): the kit
/// component part recipes extending `opraying/tailwind`'s base parts. Every
/// skin resolves on top of this base, so it doubles as the required part-key
/// list (`required_part_keys`).

///|
fn base_component_parts() -> Map[String, String] {
  let parts : Map[String, String] = Map([])
  // Badges (solid + soft status pills + dot)
  parts["badge.root.neutral"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-full border border-border bg-secondary"
  parts["badge.root.secondary"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-full border border-border bg-secondary"
  parts["badge.root.outline"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-full border border-border bg-card [backdrop-filter:var(--surface-backdrop)]"
  let solid_badge_tones : Array[(String, String, String)] = [
    ("primary", "primary", "primary-foreground"),
    ("accent", "primary", "primary-foreground"),
    ("info", "info", "info-foreground"),
    ("success", "success", "success-foreground"),
    ("warning", "warning", "warning-foreground"),
    ("danger", "destructive", "destructive-foreground"),
    ("destructive", "destructive", "destructive-foreground"),
  ]
  for bt in solid_badge_tones {
    let (tone, bg, fg) = bt
    parts["badge.root.\{tone}"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-full bg-\{bg} text-\{fg} shadow-(--shadow-2xs) [--tw-shadow-color:var(--color-\{bg}-edge)]"
    parts["badge.label.\{tone}"] = "text-xs font-semibold text-\{fg} [text-transform:var(--label-case)] [letter-spacing:var(--label-tracking)] whitespace-nowrap"
  }
  for st in ["success-soft", "warning-soft", "destructive-soft", "info-soft"] {
    let btone = if st == "success-soft" {
      "success"
    } else if st == "warning-soft" {
      "warning"
    } else if st == "destructive-soft" {
      "destructive"
    } else {
      "info"
    }
    parts["badge.root.\{st}"] = "inline-flex flex-row items-center justify-center gap-1.5 h-6 px-2.5 shrink-0 rounded-full border border-\{btone} bg-\{st}"
    parts["badge.label.\{st}"] = "text-xs font-medium text-foreground whitespace-nowrap"
  }
  parts["badge.label.neutral"] = "text-xs font-semibold text-secondary-foreground whitespace-nowrap"
  parts["badge.label.secondary"] = "text-xs font-semibold text-secondary-foreground whitespace-nowrap"
  parts["badge.label.outline"] = "text-xs font-semibold text-foreground whitespace-nowrap"
  parts["badge.dot.success"] = "w-1.5 h-1.5 shrink-0 rounded-full bg-success"
  parts["badge.dot.success-soft"] = "w-1.5 h-1.5 shrink-0 rounded-full bg-success"
  parts["badge.dot.warning"] = "w-1.5 h-1.5 shrink-0 rounded-full bg-warning"
  parts["badge.dot.warning-soft"] = "w-1.5 h-1.5 shrink-0 rounded-full bg-warning"
  parts["badge.dot.destructive"] = "w-1.5 h-1.5 shrink-0 rounded-full bg-destructive"
  parts["badge.dot.destructive-soft"] = "w-1.5 h-1.5 shrink-0 rounded-full bg-destructive"
  parts["badge.dot.danger"] = "w-1.5 h-1.5 shrink-0 rounded-full bg-destructive"
  parts["badge.dot.info"] = "w-1.5 h-1.5 shrink-0 rounded-full bg-info"
  parts["badge.dot.info-soft"] = "w-1.5 h-1.5 shrink-0 rounded-full bg-info"
  parts["badge.dot.primary"] = "w-1.5 h-1.5 shrink-0 rounded-full bg-primary"
  parts["badge.dot.neutral"] = "w-1.5 h-1.5 shrink-0 rounded-full bg-muted-foreground"
  // Surfaces (frosted glass backdrop when DesignSystemSpec enables --surface-backdrop)
  parts["card.root"] = "p-6 rounded-(--radius-card) bg-card [backdrop-filter:var(--surface-backdrop)] text-card-foreground border border-border shadow-(--shadow-card) flex flex-col gap-5 min-w-0"
  parts["dialog.panel"] = "w-full max-w-md p-6 rounded-(--radius-card) bg-popover [backdrop-filter:var(--surface-backdrop)] text-popover-foreground border border-border shadow-2xl flex flex-col gap-4 transition-all duration-200"
  // Tone surfaces & titles
  parts["tone.surface.neutral"] = "bg-card border-(length:--border-w-control) border-border"
  parts["tone.surface.info"] = "bg-card border-(length:--border-w-control) border-info"
  parts["tone.surface.success"] = "bg-card border-(length:--border-w-control) border-success"
  parts["tone.surface.warning"] = "bg-card border-(length:--border-w-control) border-warning"
  parts["tone.surface.danger"] = "bg-card border-(length:--border-w-control) border-destructive"
  parts["tone.title.neutral"] = "text-foreground"
  parts["tone.title.info"] = "text-info"
  parts["tone.title.success"] = "text-success"
  parts["tone.title.warning"] = "text-warning"
  parts["tone.title.danger"] = "text-destructive"
  // Buttons: all sizes (sm | md | lg | icon) x all variants with Signature-Style tokens
  let btn_common = "inline-flex flex-row items-center justify-center gap-2 shrink-0 rounded-(--radius-control) focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"
  let btn_sizes : Array[(String, String, String)] = [
    ("sm", "h-7 px-3", "text-xs"),
    ("md", "h-9 px-4", "text-sm"),
    ("lg", "h-11 px-6", "text-base"),
    ("icon", "w-9 h-9", "text-base"),
  ]
  let btn_variants : Array[(String, String, String)] = [
    (
      "primary", "bg-primary text-primary-foreground border-0 shadow-(--shadow-control) hover:shadow-(--shadow-control-hover) active:shadow-(--shadow-control-pressed) [--tw-shadow-color:var(--color-primary-edge)] hover:[filter:var(--hover-filter)]",
      "text-primary-foreground",
    ),
    (
      "secondary", "bg-secondary text-secondary-foreground border border-border shadow-(--shadow-control) hover:shadow-(--shadow-control-hover) active:shadow-(--shadow-control-pressed) [--tw-shadow-color:var(--color-secondary-edge)] hover:bg-hover",
      "text-secondary-foreground",
    ),
    (
      "outline", "bg-transparent text-foreground border border-border hover:bg-hover",
      "text-foreground",
    ),
    (
      "ghost", "bg-transparent text-foreground border-0 hover:bg-hover", "text-foreground",
    ),
    (
      "danger", "bg-destructive text-destructive-foreground border-0 shadow-(--shadow-control) hover:shadow-(--shadow-control-hover) active:shadow-(--shadow-control-pressed) [--tw-shadow-color:var(--color-destructive-edge)] hover:[filter:var(--hover-filter)]",
      "text-destructive-foreground",
    ),
    (
      "destructive", "bg-destructive text-destructive-foreground border-0 shadow-(--shadow-control) hover:shadow-(--shadow-control-hover) active:shadow-(--shadow-control-pressed) [--tw-shadow-color:var(--color-destructive-edge)] hover:[filter:var(--hover-filter)]",
      "text-destructive-foreground",
    ),
    (
      "success", "bg-success text-success-foreground border-0 shadow-(--shadow-control) hover:shadow-(--shadow-control-hover) active:shadow-(--shadow-control-pressed) [--tw-shadow-color:var(--color-success-edge)] hover:[filter:var(--hover-filter)]",
      "text-success-foreground",
    ),
    (
      "warning", "bg-warning text-warning-foreground border-0 shadow-(--shadow-control) hover:shadow-(--shadow-control-hover) active:shadow-(--shadow-control-pressed) [--tw-shadow-color:var(--color-warning-edge)] hover:[filter:var(--hover-filter)]",
      "text-warning-foreground",
    ),
    (
      "info", "bg-info text-info-foreground border-0 shadow-(--shadow-control) hover:shadow-(--shadow-control-hover) active:shadow-(--shadow-control-pressed) [--tw-shadow-color:var(--color-info-edge)] hover:[filter:var(--hover-filter)]",
      "text-info-foreground",
    ),
  ]
  for bs in btn_sizes {
    let (sk, sc, lsz) = bs
    for bv in btn_variants {
      let (vk, vc, fg) = bv
      parts["button.root.\{vk}.\{sk}"] = "\{btn_common} \{sc} \{vc}"
      let lbl = "\{lsz} \{fg} [font-weight:var(--label-weight)] [text-transform:var(--label-case)] [letter-spacing:var(--label-tracking)]"
      parts["button.label.\{vk}.\{sk}"] = lbl
      if sk == "md" {
        parts["button.label.\{vk}"] = lbl
      }
    }
  }
  parts["button.root"] = parts["button.root.primary.md"]
  parts["button.label"] = parts["button.label.primary"]
  // Label (weight x tone x size)
  let tones : Array[(String, String)] = [
    ("label", "text-foreground"),
    ("muted", "text-muted-foreground"),
    ("danger", "text-destructive"),
  ]
  let sizes : Array[(String, String)] = [
    ("xs", "text-xs"),
    ("sm", "text-sm"),
    ("base", "text-base"),
  ]
  for tone in tones {
    for sz in sizes {
      parts["label.regular.\{tone.0}.\{sz.0}"] = "\{sz.1} \{tone.1}"
      parts["label.bold.\{tone.0}.\{sz.0}"] = "\{sz.1} font-semibold \{tone.1}"
    }
  }
  // Kbd
  parts["kbd.root"] = "h-6 px-2 flex-row items-center justify-center rounded-sm border border-border bg-panel"
  parts["kbd.label"] = "text-xs font-mono text-muted-foreground"
  // Avatar (size x tone + initials)
  let avatar_sizes : Array[(String, String)] = [
    ("sm", "w-6 h-6"),
    ("md", "w-8 h-8"),
    ("lg", "w-10 h-10"),
  ]
  let avatar_tones : Array[(String, String)] = [
    ("accent", " bg-primary"),
    ("neutral", " bg-secondary"),
    ("success", " bg-success"),
    ("warning", " bg-warning"),
    ("danger", " bg-destructive"),
    ("indigo", " bg-indigo-500"),
    ("blue", " bg-blue-500"),
    ("teal", " bg-teal-500"),
    ("green", " bg-green-500"),
    ("orange", " bg-orange-500"),
    ("pink", " bg-pink-500"),
    ("purple", " bg-purple-500"),
    ("red", " bg-red-500"),
    ("plain", ""),
  ]
  for asz in avatar_sizes {
    for atone in avatar_tones {
      parts["avatar.root.\{asz.0}.\{atone.0}"] = "\{asz.1} shrink-0 items-center justify-center rounded-full\{atone.1}"
    }
  }
  parts["avatar.initials"] = "text-xs font-bold text-primary-foreground"
  // Skeleton
  parts["skeleton.text"] = "h-3 w-full rounded-sm bg-panel animate-pulse"
  parts["skeleton.block"] = "h-10 w-full rounded-lg bg-panel animate-pulse"
  parts["skeleton.circle"] = "w-8 h-8 rounded-full bg-panel animate-pulse"
  // Field & CodeInput
  parts["field.column"] = "w-full flex-col gap-1.5"
  parts["field.single"] = "w-full h-9 px-3 justify-center rounded-(--radius-control) corner-continuous bg-field border-(length:--border-w-control) border-input text-sm text-foreground shadow-(--shadow-field) focus:border-primary focus:shadow-(--shadow-field-focus) disabled:opacity-50"
  parts["field.multi"] = "w-full h-[72px] px-3 py-2 rounded-(--radius-control) corner-continuous bg-field border-(length:--border-w-control) border-input text-sm text-foreground shadow-(--shadow-field) focus:border-primary focus:shadow-(--shadow-field-focus) disabled:opacity-50"
  parts["code.root"] = "w-full px-3 py-1.5 rounded-[14px] corner-continuous bg-background border-(length:--border-w-control) border-border font-mono text-xs text-foreground focus:border-primary"
  // Menu & ContextMenu
  parts["menu.anchor"] = "relative"
  parts["menu.backdrop"] = "bg-transparent"
  parts["menu.panel"] = "min-w-[160px] flex-col gap-0.5 p-1 rounded-(--radius-panel) corner-continuous bg-card [backdrop-filter:var(--surface-backdrop)] border-(length:--border-w-card) border-border shadow-(--shadow-card) transition-all duration-200"
  parts["menu.item"] = "w-full h-(--control-h-sm) px-2.5 flex-row items-center justify-between gap-4 rounded-(--radius-control) bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection disabled:opacity-40 transition-colors duration-150"
  parts["menu.itemLabel"] = "text-xs text-foreground"
  // Combobox
  parts["combobox.panel"] = "min-w-[200px] max-h-56 flex-col gap-0.5 p-1 rounded-(--radius-panel) corner-continuous bg-card [backdrop-filter:var(--surface-backdrop)] border-(length:--border-w-card) border-border shadow-(--shadow-card) transition-all duration-200"
  parts["combobox.field"] = "h-(--control-h-sm) min-w-[200px] px-2.5 flex-row items-center gap-2 rounded-(--radius-control) corner-continuous bg-field border-(length:--border-w-control) border-input focus:border-primary focus-within:border-primary focus-within:ring-1 focus-within:ring-ring"
  parts["combobox.list"] = "w-full flex-col"
  // Toast
  parts["toast.region.top"] = "absolute left-3 right-3 top-3 flex-col gap-2 items-center"
  parts["toast.region.bottom"] = "absolute left-3 right-3 bottom-3 flex-col gap-2 items-center"
  parts["toast.region.top-start"] = "absolute left-3 top-3 flex-col gap-2 items-start"
  parts["toast.region.top-end"] = "absolute right-3 top-3 flex-col gap-2 items-end"
  parts["toast.region.bottom-start"] = "absolute left-3 bottom-3 flex-col gap-2 items-start"
  parts["toast.region.bottom-end"] = "absolute right-3 bottom-3 flex-col gap-2 items-end"
  parts["toast.root"] = "w-full max-w-[360px] px-3 py-2 flex-col gap-1 rounded-(--radius-panel) corner-continuous bg-card [backdrop-filter:var(--surface-backdrop)] border-(length:--border-w-card) border-border shadow-(--shadow-card) transition-all duration-200"
  parts["toast.title"] = "text-sm font-bold text-foreground"
  parts["toast.body"] = "text-xs text-muted-foreground"
  // Popover, Tooltip, Sheet
  parts["popover.panel"] = "flex-col gap-2 p-3 rounded-(--radius-panel) corner-continuous bg-card [backdrop-filter:var(--surface-backdrop)] border-(length:--border-w-card) border-border shadow-(--shadow-card) transition-all duration-200"
  parts["tooltip.panel"] = "px-2.5 py-1.5 flex-row items-center rounded-(--radius-control) corner-continuous bg-elevated border-(length:--border-w-control) border-border shadow-md"
  parts["tooltip.label"] = "text-xs font-medium text-foreground"
  parts["sheet.panel"] = "flex-col gap-3 p-(--card-pad) bg-card [backdrop-filter:var(--surface-backdrop)] border-(length:--border-w-card) border-border shadow-(--shadow-card) transition-all duration-200"
  parts["sheet.backdrop"] = "bg-[#00000066]"
  // Switch & Tabs micro-interactions (no unitless [digits])
  parts["switch.track"] = "w-[40px] h-[24px] p-[2px] shrink-0 flex-row items-center rounded-full bg-raised checked:bg-primary hover:opacity-90 focus-visible:ring-2 focus-visible:ring-ring active:opacity-80 disabled:opacity-40 transition-all duration-150"
  parts["switch.thumb"] = "w-[20px] h-[20px] rounded-full bg-card shadow-sm transition-all duration-150"
  parts["tab.root"] = "h-8 px-3.5 flex-row items-center justify-center rounded-(--radius-control) bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-card selected:bg-card selected:shadow-xs disabled:opacity-40 transition-colors duration-150"
  // Thread, Composer, ThreadList
  parts["thread.scroll"] = "flex-1"
  parts["thread.shell"] = "w-full h-full flex-col bg-background"
  parts["thread.list"] = "w-full flex-col gap-3 p-4"
  parts["composer.bar"] = "w-full shrink-0 flex-row items-end gap-2 px-3 py-3"
  parts["composer.field"] = "flex-1 min-w-0"
  parts["threadList.shell"] = "w-full h-full flex-col bg-background"
  parts["threadList.row.selected"] = "w-full flex-row items-center gap-2 px-2 rounded-lg app-region-no-drag bg-primary hover:bg-primary focus-visible:ring-2 focus-visible:ring-ring active:bg-primary"
  parts["threadList.row.idle"] = "w-full flex-row items-center gap-2 px-2 rounded-lg app-region-no-drag bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-hover"
  parts["threadList.row.selectedPressScale"] = "w-full flex-row items-center gap-2 px-2 rounded-lg app-region-no-drag bg-primary hover:bg-primary focus-visible:ring-2 focus-visible:ring-ring active:bg-primary active:scale-95 transition-transform"
  parts["threadList.row.idlePressScale"] = "w-full flex-row items-center gap-2 px-2 rounded-lg app-region-no-drag bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-hover active:scale-95 transition-transform"
  parts["threadList.title.selected"] = "text-sm font-bold text-primary-foreground"
  parts["threadList.title.idle"] = "text-sm text-foreground"
  parts["threadList.meta.selected"] = "text-xs text-primary-foreground"
  parts["threadList.meta.idle"] = "text-xs text-muted-foreground"
  // ToggleGroup
  parts["toggle.row"] = "flex-row flex-wrap items-center gap-1.5"
  // IconButton
  let icon_variants : Array[(String, String, String)] = [
    (
      "primary", "bg-primary hover:opacity-80 focus-visible:ring-2 focus-visible:ring-ring active:opacity-70",
      "text-xs font-bold text-primary-foreground",
    ),
    (
      "secondary", "bg-secondary hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection",
      "text-xs text-secondary-foreground",
    ),
    (
      "ghost", "bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection",
      "text-xs text-foreground",
    ),
    (
      "danger", "bg-destructive hover:opacity-80 focus-visible:ring-2 focus-visible:ring-ring active:opacity-70",
      "text-xs font-bold text-destructive-foreground",
    ),
    (
      "outline", "bg-transparent border-(length:--border-w-control) border-border hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection",
      "text-xs text-foreground",
    ),
  ]
  for iv in icon_variants {
    parts["icon.root.\{iv.0}.sm"] = "w-7 h-7 shrink-0 flex-row items-center justify-center rounded-(--radius-control) corner-continuous \{iv.1} disabled:opacity-40"
    parts["icon.root.\{iv.0}.md"] = "w-8 h-8 shrink-0 flex-row items-center justify-center rounded-(--radius-control) corner-continuous \{iv.1} disabled:opacity-40"
    parts["icon.label.\{iv.0}"] = iv.2
  }
  // Progress indeterminate
  parts["progress.indicatorIndeterminate"] = "h-full rounded-full bg-primary animate-pulse"
  // Spinner
  parts["spinner.row"] = "flex-row items-center gap-2"
  parts["spinner.sm"] = "w-3.5 h-3.5 shrink-0 items-center justify-center animate-spin"
  parts["spinner.md"] = "w-5 h-5 shrink-0 items-center justify-center animate-spin"
  // Callout
  parts["callout.neutral"] = "w-full flex-col gap-1 rounded-(--radius-panel) corner-continuous border-(length:--border-w-control) border-border bg-card px-3.5 py-2.5"
  parts["callout.info"] = "w-full flex-col gap-1 rounded-(--radius-panel) corner-continuous border-(length:--border-w-control) border-info bg-info-soft px-3.5 py-2.5"
  parts["callout.success"] = "w-full flex-col gap-1 rounded-(--radius-panel) corner-continuous border-(length:--border-w-control) border-success bg-success-soft px-3.5 py-2.5"
  parts["callout.warning"] = "w-full flex-col gap-1 rounded-(--radius-panel) corner-continuous border-(length:--border-w-control) border-warning bg-warning-soft px-3.5 py-2.5"
  parts["callout.danger"] = "w-full flex-col gap-1 rounded-(--radius-panel) corner-continuous border-(length:--border-w-control) border-destructive bg-destructive-soft px-3.5 py-2.5"
  parts["callout.title.neutral"] = "text-xs font-bold text-foreground"
  parts["callout.title.info"] = "text-xs font-bold text-info"
  parts["callout.title.success"] = "text-xs font-bold text-success"
  parts["callout.title.warning"] = "text-xs font-bold text-warning"
  parts["callout.title.danger"] = "text-xs font-bold text-destructive"
  parts["callout.detail"] = "text-xs text-foreground"
  // Breadcrumb
  parts["breadcrumb.row"] = "flex-row flex-wrap items-center gap-1"
  parts["breadcrumb.sep"] = "text-xs text-muted-foreground"
  parts["breadcrumb.item.current"] = "h-6 px-1 flex-row items-center"
  parts["breadcrumb.item.idle"] = "h-6 px-1 flex-row items-center rounded-sm bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection"
  parts["breadcrumb.label.current"] = "text-xs font-bold text-foreground"
  parts["breadcrumb.label.idle"] = "text-xs text-muted-foreground"
  // Pagination
  parts["pagination.row"] = "flex-row flex-wrap items-center gap-1"
  parts["pagination.gap"] = "w-4 items-center justify-center"
  parts["pagination.gapLabel"] = "text-xs text-muted-foreground"
  parts["pagination.root"] = "h-(--control-h-sm) min-w-7 px-2 flex-row items-center justify-center rounded-(--radius-control) bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection selected:bg-primary disabled:opacity-40"
  parts["pagination.label"] = "text-xs text-foreground selected:font-bold selected:text-primary-foreground disabled:text-muted-foreground"
  // Accordion (card-styled disclosure matching Studio Inspector Rail)
  parts["accordion.root"] = "w-full flex-col gap-2.5"
  parts["accordion.item"] = "w-full flex-col rounded-(--radius-card) border-(length:--border-w-card) border-border-soft bg-card [backdrop-filter:var(--surface-backdrop)] shadow-xs"
  parts["accordion.trigger"] = "w-full h-10 px-3.5 flex-row items-center justify-between gap-3 bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring transition-colors duration-150"
  parts["accordion.content"] = "w-full flex-col"
  parts["accordion.title"] = "text-xs font-semibold text-foreground"
  parts["accordion.mark"] = "text-xs font-mono font-bold text-muted-foreground"
  parts["accordion.body"] = "w-full flex-col gap-2.5 px-3.5 pb-3.5 pt-1 text-xs text-muted-foreground"
  // Toolbar & ToolButton
  parts["toolbar.strip"] = "w-full shrink-0 flex-col"
  parts["toolbar.root"] = "w-full h-9 shrink-0 flex-row items-center gap-2 px-3 bg-card"
  parts["toolbar.title"] = "text-sm font-semibold text-foreground"
  parts["toolbar.meta"] = "text-xs text-muted-foreground"
  parts["toolbar.spacer"] = "flex-1"
  parts["toolbar.rule"] = "w-full h-px shrink-0 bg-border"
  parts["toolbar.divider"] = "w-px h-[18px] shrink-0 bg-border"
  parts["tool.button"] = "h-6 px-2 flex-row items-center justify-center gap-1 rounded-[5px] corner-continuous bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring active:bg-selection checked:bg-selection checked:hover:bg-selection disabled:opacity-40 transition-colors duration-150"
  parts["tool.buttonLabel"] = "text-xs text-foreground checked:font-bold checked:text-primary disabled:text-muted-foreground"
  // SegmentedControl & SearchField
  parts["segment.track"] = "h-[30px] p-[3px] shrink-0 flex-row items-center gap-1 rounded-(--radius-control) corner-continuous border-(length:--border-w-control) border-border-soft bg-panel"
  parts["segment.root"] = "h-6 px-2.5 flex-row items-center justify-center gap-1 rounded-sm corner-continuous bg-transparent hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring checked:bg-card selected:bg-card disabled:opacity-40 transition-colors duration-150"
  parts["segment.label"] = "text-xs text-muted-foreground checked:font-bold checked:text-foreground selected:font-bold selected:text-foreground"
  parts["segment.count"] = "text-xs text-muted-foreground"
  parts["search.row"] = "flex-1 h-(--control-h-sm) flex-row items-center gap-2 min-w-0"
  parts["search.count"] = "shrink-0 text-xs text-muted-foreground"
  // Native kit extras
  parts["otp.slot"] = "w-9 h-10 items-center justify-center rounded-(--radius-control) bg-field border-(length:--border-w-control) border-input text-center text-sm font-mono font-bold text-foreground focus:border-primary focus:ring-1 focus:ring-ring"
  parts["calendar.root"] = "w-[264px] flex-col gap-2 p-3 rounded-(--radius-card) bg-card border-(length:--border-w-card) border-border"
  // P6a batch2 slots (CalendarGrid/TimeField/ColorPicker): the layout
  // classes the UiKitReactive originals carried as literals, now recipes.
  parts["calendar.day"] = "flex-1 min-w-[40px] h-[32px] shrink-0 rounded-[6px] items-center justify-center"
  parts["timefield.root"] = "px-2 py-1.5 rounded-(--radius-control) border border-input bg-field items-center gap-2 self-start"
  parts["timefield.value"] = "text-[13px] font-mono font-semibold tabular-nums min-w-[1.75rem] text-center text-foreground"
  parts["colorpicker.root"] = "max-w-[22rem] gap-2.5 self-start items-start"
  parts["colorpicker.swatch"] = "w-6 h-6 rounded-md"
  parts["colorpicker.preview"] = "w-8 h-8 rounded-(--radius-control) border border-border shrink-0"
  // Catalog slot part keys (P4c): every slot a catalog component declares
  // has a base recipe, so the required list covers the whole registry.
  parts["breadcrumb.root"] = "flex-row flex-wrap items-center gap-1"
  parts["breadcrumb.item"] = "h-6 px-1 flex-row items-center rounded-sm"
  parts["breadcrumb.separator"] = "text-xs text-muted-foreground"
  parts["pagination.button"] = "h-8 min-w-8 px-2 flex-row items-center justify-center rounded-md border border-border bg-card text-sm text-foreground hover:bg-hover focus-visible:ring-2 focus-visible:ring-ring"
  parts["empty_state.root"] = "flex-col items-center justify-center gap-2 p-6"
  parts["empty_state.title"] = "text-sm font-semibold text-foreground"
  parts["empty_state.detail"] = "text-xs text-muted-foreground"
  parts["nav.header"] = "w-full shrink-0 flex-row items-center gap-2 px-3 h-11 border-b border-border bg-background"
  parts["nav.content"] = "w-full flex-1 min-h-0 flex-col"
  parts["nav.screen"] = "w-full flex-1 min-h-0 flex-col"
  parts["nav.tabs"] = "w-full shrink-0 flex-row items-center gap-1 px-2 border-b border-border bg-background"
  parts["nav.sidebar"] = "h-full shrink-0 flex-col border-r border-border bg-card"
  parts["nav.trailing"] = "h-full shrink-0 flex-col border-l border-border bg-card"
  parts["nav.toolbar"] = "w-full shrink-0 flex-row items-center gap-2 px-2 h-10"
  parts["icon.root"] = "flex-row items-center justify-center shrink-0"
  parts["chart.root"] = "flex-col gap-2"
  parts["math.root"] = "flex-row items-center"
  parts["richtext.root"] = "flex-col gap-2 text-sm text-foreground"
  parts["markdown.root"] = "flex-col gap-3 text-sm text-foreground"
  // P6a batch 3 slots
  parts["alertdialog.backdrop"] = "fixed inset-0 z-50 w-full h-full items-center justify-center p-6 bg-[#00000066]"
  parts["alertdialog.panel"] = "w-[400px] max-w-full p-5 rounded-(--radius-card) bg-popover [backdrop-filter:var(--surface-backdrop)] text-popover-foreground border border-border shadow-2xl flex-col gap-3 transition-all duration-200"
  parts["terminal.root"] = "w-full p-3 rounded-(--radius-card) bg-card text-card-foreground border border-border shadow-(--shadow-card) flex-col gap-2"
  parts["terminal.buffer"] = "w-full p-2.5 gap-1 rounded-(--radius-control) bg-background border border-border flex-col"
  parts["carousel.root"] = "w-full rounded-(--radius-control) border border-border bg-card p-3 gap-3 flex-col"
  parts["carousel.viewport"] = "w-full min-h-[96px] rounded-(--radius-control) bg-background border border-border p-3 justify-center flex-col"
  parts["collapsing_header.root"] = "w-full overflow-hidden border-b border-border bg-elevated justify-end gap-1 flex-col"
  parts["hovercard.panel"] = "w-60 p-3 rounded-(--radius-panel) corner-continuous bg-card [backdrop-filter:var(--surface-backdrop)] border-(length:--border-w-card) border-border shadow-(--shadow-card) flex-col gap-1 transition-all duration-200"
  parts["menubar.root"] = "h-[34px] px-2 gap-1 flex-row items-center rounded-(--radius-control) border border-border bg-card self-start"
  parts["menubar.item"] = "h-[26px] px-2.5 rounded-[5px] flex-row items-center justify-center hover:bg-hover shrink-0"
  parts["inspector.root"] = "w-full min-w-[420px] max-h-72 p-2 rounded-lg gap-0.5 flex-col bg-panel"
  parts["inspector.row"] = "w-full px-2 py-1 rounded flex-row items-center justify-between gap-2 bg-card"
  parts["collapsible.root"] = "w-full rounded-(--radius-control) border border-border bg-card overflow-hidden flex-col"
  parts["collapsible.content"] = "w-full px-3 py-2.5 border-t border-border bg-background flex-col"
  parts["roller.root"] = "flex-row items-center shrink-0"
  parts["roller.digit"] = "w-[14px] h-[28px] overflow-hidden shrink-0 items-center justify-start"
  parts["statcard.root"] = "flex-1 w-auto p-6 rounded-(--radius-card) bg-card text-card-foreground border border-border shadow-(--shadow-card) flex-col gap-1 min-w-0"
  parts["statcard.title"] = "text-xs font-semibold text-muted-foreground"
  parts["statcard.value"] = "text-2xl font-bold text-foreground"
  parts["kvtable.root"] = "w-full flex-col gap-1"
  parts["kvtable.row"] = "w-full flex-row items-center justify-between px-3 py-2 bg-card border border-border rounded-[6px]"
  parts["link.root"] = "flex-row items-center gap-1 px-1.5 py-0.5 rounded-[4px] hover:bg-hover self-start"
  parts["link.label"] = "text-[12px] font-medium text-primary underline"
  parts["avatargroup.root"] = "flex-row items-center self-start"
  parts["avatargroup.overflow"] = "w-8 h-8 rounded-full border-2 border-canvas bg-elevated items-center justify-center shrink-0 -ml-2"
  parts["glasscard.root"] = "rounded-[16px] p-4 gap-3 border border-border/50 bg-card [backdrop-filter:var(--surface-backdrop)] flex-col"
  parts["glasscard.title"] = "text-sm font-bold text-foreground"
  parts["aspectratio.root"] = "rounded-(--radius-control) border border-border bg-card overflow-hidden items-center justify-center shrink-0"
  parts["shortcutsheet.panel"] = "w-80 flex-col gap-1"
  parts["shortcutsheet.row"] = "w-full px-3 py-1.5 rounded-md flex-row items-center justify-between gap-4 bg-card"
  parts
}

///|
/// Return workbench & data component part recipes (`table.*`, `tree.*`, `sidebar.*`,
/// `split.*`, `empty.*`, `command.*`) using 100% semantic Tailwind tokens.
fn workbench_parts() -> Map[String, String] {
  Map([
    (
      "table.root", "w-full min-w-[420px] flex-col rounded-(--radius-card) border-(length:--border-w-card) border-border bg-card overflow-hidden",
    ),
    (
      "table.header", "w-full flex-row items-center bg-panel border-b border-border px-3 h-(--control-h-sm)",
    ),
    (
      "table.headCell", "flex-1 text-xs font-semibold text-muted-foreground text-left",
    ),
    (
      "table.row", "w-full flex-row items-center px-3 h-(--control-h-md) border-b border-border-soft bg-card hover:bg-hover selected:bg-selection transition-colors duration-150",
    ),
    ("table.cell", "flex-1 text-xs text-foreground"),
    ("tree.root", "w-full flex-col gap-0.5"),
    (
      "tree.row", "w-full h-(--control-h-sm) px-2 flex-row items-center gap-1.5 rounded-(--radius-control) bg-transparent hover:bg-hover selected:bg-selection transition-colors duration-150",
    ),
    ("tree.label", "text-xs text-foreground"),
    ("tree.chevron", "w-4 text-xs font-mono text-muted-foreground"),
    (
      "sidebar.shell", "w-full flex-row rounded-(--radius-card) border-(length:--border-w-card) border-border bg-background overflow-hidden",
    ),
    (
      "sidebar.rail", "w-[220px] shrink-0 flex-col gap-2 p-2 bg-sidebar border-r border-border",
    ),
    (
      "sidebar.sectionTitle", "px-2 pt-1 text-xs font-semibold text-muted-foreground",
    ),
    (
      "sidebar.item", "w-full h-(--control-h-sm) px-2.5 flex-row items-center justify-between rounded-(--radius-control) bg-transparent text-xs text-foreground hover:bg-hover selected:bg-selection selected:font-semibold transition-colors duration-150",
    ),
    ("sidebar.main", "flex-1 flex-col p-4 bg-background"),
    ("split.root", "w-full flex-row items-stretch"),
    ("split.pane", "flex-1 min-w-0"),
    (
      "split.divider", "w-1 shrink-0 bg-border hover:bg-primary cursor-col-resize",
    ),
    (
      "empty.root", "w-full flex-col items-center justify-center gap-2 p-6 rounded-(--radius-card) border-(length:--border-w-control) border-border bg-card",
    ),
    ("empty.title", "text-sm font-semibold text-foreground"),
    ("empty.detail", "text-xs text-muted-foreground"),
    (
      "command.panel", "w-full max-w-[480px] flex-col gap-2 p-3 rounded-(--radius-card) corner-continuous bg-card [backdrop-filter:var(--surface-backdrop)] border-(length:--border-w-card) border-border shadow-(--shadow-card) transition-all duration-200",
    ),
    ("command.list", "w-full flex-col gap-0.5 max-h-[280px] overflow-y-auto"),
  ])
}
