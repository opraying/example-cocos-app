///|
/// Extended Tier 1 + Tier 2 `ComponentSpec` catalog (33 total core & compound specs)
/// and structured JSON catalog export for multi-target codegen & AI Agent skills.

///|
pub fn input_spec() -> ComponentSpec {
  {
    name: "ui-kit::Input",
    js_name: "Input",
    meta: ComponentMeta::new(
      role="textbox",
      states=["focus", "disabled", "invalid"],
      focusable=true,
      native_widget=NativeWidgetKind::TextField.ordinal(),
    ),
    layer: Core,
    slots: [SlotSpec::new("input-root", part_key="input.root", role="textbox")],
    props: [
      PropSpec::value("value", ty=Text),
      PropSpec::value("placeholder", ty=Text),
      PropSpec::value("disabled", ty=Bool),
      PropSpec::value("kind", ty=Text),
    ],
    events: [EventSpec::new("input", payload=Text)],
    actions: [
      ActionSpec::new("set_value", arg=Text, ret=Text),
      ActionSpec::new("clear"),
    ],
  }
}

///|
pub fn textarea_spec() -> ComponentSpec {
  {
    name: "ui-kit::TextArea",
    js_name: "TextArea",
    meta: ComponentMeta::new(
      role="textbox",
      states=["focus", "disabled"],
      focusable=true,
      native_widget=NativeWidgetKind::TextArea.ordinal(),
    ),
    layer: Core,
    slots: [
      SlotSpec::new("textarea-root", part_key="field.multi", role="textbox"),
    ],
    props: [
      PropSpec::value("value", ty=Text),
      PropSpec::value("placeholder", ty=Text),
      PropSpec::value("disabled", ty=Bool),
    ],
    events: [EventSpec::new("input", payload=Text)],
    actions: [ActionSpec::new("set_value", arg=Text, ret=Text)],
  }
}

///|
pub fn field_spec() -> ComponentSpec {
  {
    name: "ui-kit::Field",
    js_name: "Field",
    meta: ComponentMeta::new(role="group"),
    layer: Core,
    slots: [
      SlotSpec::new("field-root", part_key="field.column", role="group"),
      SlotSpec::new("field-label", part_key="label.bold.label.xs"),
      SlotSpec::new("field-hint", part_key="label.regular.muted.xs"),
      SlotSpec::new("field-error", part_key="label.regular.danger.xs"),
    ],
    props: [
      PropSpec::value("label", ty=Text),
      PropSpec::value("hint", ty=Text),
      PropSpec::value("error", ty=Text),
      PropSpec::slot("children"),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn slider_spec() -> ComponentSpec {
  {
    name: "ui-kit::Slider",
    js_name: "Slider",
    meta: ComponentMeta::new(
      role="slider",
      states=["focus-visible", "disabled"],
      focusable=true,
      native_widget=NativeWidgetKind::Slider.ordinal(),
    ),
    layer: Core,
    slots: [
      SlotSpec::new("slider-root", part_key="slider.root", role="slider"),
      SlotSpec::new("slider-track", part_key="slider.track"),
      SlotSpec::new("slider-range", part_key="slider.range"),
      SlotSpec::new("slider-thumb", part_key="slider.thumb"),
    ],
    props: [
      PropSpec::value("value", ty=Float),
      PropSpec::value("min", ty=Float),
      PropSpec::value("max", ty=Float),
      PropSpec::value("step", ty=Float),
      PropSpec::value("disabled", ty=Bool),
    ],
    events: [EventSpec::new("change", payload=Float)],
    actions: [
      ActionSpec::new("set_value", arg=Float, ret=Float),
      ActionSpec::new("increment", ret=Float),
      ActionSpec::new("decrement", ret=Float),
    ],
  }
}

///|
pub fn progress_spec() -> ComponentSpec {
  {
    name: "ui-kit::Progress",
    js_name: "Progress",
    meta: ComponentMeta::new(
      role="progressbar",
      native_widget=NativeWidgetKind::Progress.ordinal(),
    ),
    layer: Core,
    slots: [
      SlotSpec::new(
        "progress-root",
        part_key="progress.root",
        role="progressbar",
      ),
      SlotSpec::new("progress-track", part_key="progress.track"),
      SlotSpec::new("progress-indicator", part_key="progress.indicator"),
      SlotSpec::new("progress-label", part_key="progress.label"),
    ],
    props: [
      PropSpec::value("value", ty=Float),
      PropSpec::value("indeterminate", ty=Bool),
      PropSpec::value("label", ty=Text),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn separator_spec() -> ComponentSpec {
  {
    name: "ui-kit::Separator",
    js_name: "Separator",
    meta: ComponentMeta::new(role="separator"),
    layer: Core,
    slots: [
      SlotSpec::new(
        "separator-root",
        part_key="separator.root",
        role="separator",
      ),
    ],
    props: [PropSpec::value("vertical", ty=Bool)],
    events: [],
    actions: [],
  }
}

///|
pub fn callout_spec() -> ComponentSpec {
  {
    name: "ui-kit::Callout",
    js_name: "Callout",
    meta: ComponentMeta::new(role="note"),
    layer: Core,
    slots: [
      SlotSpec::new("callout-root", part_key="callout.neutral", role="note"),
      SlotSpec::new("callout-title", part_key="callout.title.neutral"),
    ],
    props: [
      PropSpec::value("tone", ty=Text),
      PropSpec::value("title", ty=Text),
      PropSpec::slot("children"),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn skeleton_spec() -> ComponentSpec {
  {
    name: "ui-kit::Skeleton",
    js_name: "Skeleton",
    meta: ComponentMeta::new(role="presentation"),
    layer: Core,
    slots: [SlotSpec::new("skeleton-root", part_key="skeleton.block")],
    props: [PropSpec::value("variant", ty=Text)],
    events: [],
    actions: [],
  }
}

///|
pub fn avatar_spec() -> ComponentSpec {
  {
    name: "ui-kit::Avatar",
    js_name: "Avatar",
    meta: ComponentMeta::new(role="img"),
    layer: Core,
    slots: [
      SlotSpec::new("avatar-root", part_key="avatar.root.md.accent", role="img"),
      SlotSpec::new("avatar-initials", part_key="avatar.initials"),
    ],
    props: [
      PropSpec::value("initials", ty=Text),
      PropSpec::value("size", ty=Text),
      PropSpec::value("tone", ty=Text),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn kbd_spec() -> ComponentSpec {
  {
    name: "ui-kit::Kbd",
    js_name: "Kbd",
    meta: ComponentMeta::new(),
    layer: Core,
    slots: [
      SlotSpec::new("kbd-root", part_key="kbd.root"),
      SlotSpec::new("kbd-label", part_key="kbd.label"),
    ],
    props: [PropSpec::value("text", ty=Text)],
    events: [],
    actions: [],
  }
}

///|
pub fn radio_group_spec() -> ComponentSpec {
  {
    name: "ui-kit::RadioGroup",
    js_name: "RadioGroup",
    meta: ComponentMeta::new(
      role="radiogroup",
      states=["checked", "disabled", "focus-visible"],
      focusable=true,
      native_widget=NativeWidgetKind::Radio.ordinal(),
    ),
    layer: Core,
    slots: [
      SlotSpec::new("radio-root", part_key="radio.root", role="radiogroup"),
      SlotSpec::new("radio-option", part_key="radio.option"),
      SlotSpec::new("radio-control", part_key="radio.control", role="radio"),
    ],
    props: [PropSpec::value("value", ty=Text), PropSpec::slot("items")],
    events: [EventSpec::new("change", payload=Text)],
    actions: [ActionSpec::new("select", arg=Text, ret=Text)],
  }
}

///|
pub fn toggle_group_spec() -> ComponentSpec {
  {
    name: "ui-kit::ToggleGroup",
    js_name: "ToggleGroup",
    meta: ComponentMeta::new(
      role="group",
      states=["selected", "disabled", "focus-visible"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("toggle-row", part_key="toggle.row", role="group"),
      SlotSpec::new("toggle-item", part_key="button.root.secondary.sm"),
    ],
    props: [PropSpec::value("value", ty=Text), PropSpec::slot("items")],
    events: [EventSpec::new("change", payload=Text)],
    actions: [ActionSpec::new("toggle", arg=Text, ret=Bool)],
  }
}

///|
pub fn accordion_spec() -> ComponentSpec {
  {
    name: "ui-kit::Accordion",
    js_name: "Accordion",
    meta: ComponentMeta::new(
      role="region",
      states=["expanded", "disabled", "focus-visible"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("accordion-root", part_key="accordion.root"),
      SlotSpec::new("accordion-item", part_key="accordion.item"),
      SlotSpec::new(
        "accordion-trigger",
        part_key="accordion.trigger",
        role="button",
      ),
      SlotSpec::new("accordion-title", part_key="accordion.title"),
      SlotSpec::new("accordion-content", part_key="accordion.content"),
      SlotSpec::new("accordion-body", part_key="accordion.body"),
    ],
    props: [PropSpec::value("openIds", ty=Json), PropSpec::slot("items")],
    events: [EventSpec::new("toggle", payload=Text)],
    actions: [ActionSpec::new("toggle", arg=Text, ret=Bool)],
  }
}

///|
pub fn dialog_spec() -> ComponentSpec {
  {
    name: "ui-kit::Dialog",
    js_name: "Dialog",
    meta: ComponentMeta::new(
      role="dialog",
      states=["open", "starting", "ending"],
      focusable=true,
      native_widget=NativeWidgetKind::Dialog.ordinal(),
    ),
    layer: Core,
    slots: [
      SlotSpec::new("dialog-backdrop", part_key="dialog.backdrop"),
      SlotSpec::new("dialog-panel", part_key="dialog.panel", role="dialog"),
    ],
    props: [
      PropSpec::value("open", ty=Bool),
      PropSpec::value("title", ty=Text),
      PropSpec::slot("children"),
    ],
    events: [EventSpec::new("dismiss")],
    actions: [ActionSpec::new("open"), ActionSpec::new("close")],
  }
}

///|
pub fn sheet_spec() -> ComponentSpec {
  {
    name: "ui-kit::Sheet",
    js_name: "Sheet",
    meta: ComponentMeta::new(
      role="dialog",
      states=["open", "starting", "ending"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("sheet-backdrop", part_key="sheet.backdrop"),
      SlotSpec::new("sheet-panel", part_key="sheet.panel", role="dialog"),
    ],
    props: [
      PropSpec::value("open", ty=Bool),
      PropSpec::value("side", ty=Text),
      PropSpec::slot("children"),
    ],
    events: [EventSpec::new("dismiss")],
    actions: [ActionSpec::new("open"), ActionSpec::new("close")],
  }
}

///|
pub fn popover_spec() -> ComponentSpec {
  {
    name: "ui-kit::Popover",
    js_name: "Popover",
    meta: ComponentMeta::new(
      role="dialog",
      states=["open", "starting", "ending"],
      native_widget=NativeWidgetKind::Popover.ordinal(),
    ),
    layer: Core,
    slots: [
      SlotSpec::new("popover-panel", part_key="popover.panel", role="dialog"),
    ],
    props: [PropSpec::value("open", ty=Bool), PropSpec::slot("children")],
    events: [EventSpec::new("dismiss")],
    actions: [ActionSpec::new("open"), ActionSpec::new("close")],
  }
}

///|
pub fn tooltip_spec() -> ComponentSpec {
  {
    name: "ui-kit::Tooltip",
    js_name: "Tooltip",
    meta: ComponentMeta::new(role="tooltip", states=["open"]),
    layer: Core,
    slots: [
      SlotSpec::new("tooltip-panel", part_key="tooltip.panel", role="tooltip"),
      SlotSpec::new("tooltip-label", part_key="tooltip.label"),
    ],
    props: [PropSpec::value("text", ty=Text), PropSpec::value("open", ty=Bool)],
    events: [],
    actions: [],
  }
}

///|
pub fn menu_spec() -> ComponentSpec {
  {
    name: "ui-kit::Menu",
    js_name: "Menu",
    meta: ComponentMeta::new(
      role="menu",
      states=["open", "highlighted", "disabled"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("menu-panel", part_key="menu.panel", role="menu"),
      SlotSpec::new("menu-item", part_key="menu.item", role="menuitem"),
      SlotSpec::new("menu-item-label", part_key="menu.itemLabel"),
    ],
    props: [
      PropSpec::value("open", ty=Bool),
      PropSpec::value("highlighted", ty=Text),
      PropSpec::slot("items"),
    ],
    events: [EventSpec::new("select", payload=Text)],
    actions: [
      ActionSpec::new("select", arg=Text, ret=Text),
      ActionSpec::new("close"),
    ],
  }
}

///|
pub fn select_spec() -> ComponentSpec {
  {
    name: "ui-kit::Select",
    js_name: "Select",
    meta: ComponentMeta::new(
      role="combobox",
      states=["open", "selected", "highlighted", "disabled"],
      focusable=true,
      native_widget=NativeWidgetKind::Select.ordinal(),
    ),
    layer: Core,
    slots: [
      SlotSpec::new(
        "select-trigger",
        part_key="select.trigger",
        role="combobox",
      ),
      SlotSpec::new("select-panel", part_key="select.panel", role="listbox"),
      SlotSpec::new("select-option", part_key="select.option", role="option"),
    ],
    props: [
      PropSpec::value("value", ty=Text),
      PropSpec::value("placeholder", ty=Text),
      PropSpec::value("open", ty=Bool),
      PropSpec::slot("items"),
    ],
    events: [EventSpec::new("change", payload=Text)],
    actions: [
      ActionSpec::new("open"),
      ActionSpec::new("close"),
      ActionSpec::new("select", arg=Text, ret=Text),
    ],
  }
}

///|
pub fn toast_spec() -> ComponentSpec {
  {
    name: "ui-kit::Toast",
    js_name: "Toast",
    meta: ComponentMeta::new(role="status", states=["open"]),
    layer: Core,
    slots: [
      SlotSpec::new("toast-region", part_key="toast.region.bottom-end"),
      SlotSpec::new("toast-root", part_key="toast.root", role="status"),
      SlotSpec::new("toast-title", part_key="toast.title"),
      SlotSpec::new("toast-body", part_key="toast.body"),
    ],
    props: [
      PropSpec::value("title", ty=Text),
      PropSpec::value("body", ty=Text),
      PropSpec::value("placement", ty=Text),
    ],
    events: [EventSpec::new("dismiss")],
    actions: [ActionSpec::new("dismiss")],
  }
}

///|
pub fn breadcrumb_spec() -> ComponentSpec {
  {
    name: "ui-kit::Breadcrumb",
    js_name: "Breadcrumb",
    meta: ComponentMeta::new(role="navigation"),
    layer: Core,
    slots: [
      SlotSpec::new(
        "breadcrumb-root",
        part_key="breadcrumb.root",
        role="navigation",
      ),
      SlotSpec::new("breadcrumb-item", part_key="breadcrumb.item"),
      SlotSpec::new("breadcrumb-separator", part_key="breadcrumb.separator"),
    ],
    props: [
      PropSpec::value("items", ty=Structured("BreadcrumbItem[]")),
      PropSpec::value("separator", ty=Text),
    ],
    events: [EventSpec::new("navigate", payload=Text)],
    actions: [],
  }
}

///|
pub fn pagination_spec() -> ComponentSpec {
  {
    name: "ui-kit::Pagination",
    js_name: "Pagination",
    meta: ComponentMeta::new(role="navigation", focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new(
        "pagination-root",
        part_key="pagination.root",
        role="navigation",
      ),
      SlotSpec::new(
        "pagination-button",
        part_key="pagination.button",
        role="button",
      ),
    ],
    props: [
      PropSpec::value("page", ty=Int),
      PropSpec::value("total_pages", ty=Int),
      PropSpec::value("disabled", ty=Bool),
      PropSpec::value("prev_label", ty=Text),
      PropSpec::value("next_label", ty=Text),
    ],
    events: [EventSpec::new("change", payload=Int)],
    actions: [],
  }
}

///|
pub fn empty_state_spec() -> ComponentSpec {
  {
    name: "ui-kit::EmptyState",
    js_name: "EmptyState",
    meta: ComponentMeta::new(role="status"),
    layer: Core,
    slots: [
      SlotSpec::new(
        "empty-state-root",
        part_key="empty_state.root",
        role="status",
      ),
      SlotSpec::new("empty-state-title", part_key="empty_state.title"),
      SlotSpec::new("empty-state-detail", part_key="empty_state.detail"),
    ],
    props: [
      PropSpec::value("title", ty=Text),
      PropSpec::value("detail", ty=Text),
      PropSpec::slot("children"),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn combobox_spec() -> ComponentSpec {
  {
    name: "ui-kit::Combobox",
    js_name: "Combobox",
    meta: ComponentMeta::new(
      role="combobox",
      states=["open", "selected", "disabled", "focus"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("combobox-input", part_key="input.root", role="combobox"),
      SlotSpec::new("combobox-panel", part_key="combobox.panel", role="listbox"),
    ],
    props: [
      PropSpec::value("options", ty=Structured("SelectOption[]")),
      PropSpec::value("query", ty=Text),
      PropSpec::value("placeholder", ty=Text),
      PropSpec::value("open", ty=Bool),
      PropSpec::value("selected", ty=Text),
    ],
    events: [
      EventSpec::new("query", payload=Text),
      EventSpec::new("select", payload=Text),
    ],
    actions: [
      ActionSpec::new("open"),
      ActionSpec::new("close"),
      ActionSpec::new("select", arg=Text, ret=Text),
      ActionSpec::new("set_value", arg=Text, ret=Text),
    ],
  }
}

///|
pub fn command_palette_spec() -> ComponentSpec {
  {
    name: "ui-kit::CommandPalette",
    js_name: "CommandPalette",
    meta: ComponentMeta::new(
      role="dialog",
      states=["open", "highlighted"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("command-panel", part_key="command.panel", role="dialog"),
      SlotSpec::new("command-list", part_key="command.list", role="menu"),
    ],
    props: [
      PropSpec::value("open", ty=Bool),
      PropSpec::value("commands", ty=Structured("CommandItem[]")),
      PropSpec::value("query", ty=Text),
      PropSpec::value("placeholder", ty=Text),
      PropSpec::value("highlighted", ty=Text),
    ],
    events: [
      EventSpec::new("query", payload=Text),
      EventSpec::new("select", payload=Text),
      EventSpec::new("dismiss"),
    ],
    actions: [
      ActionSpec::new("open"),
      ActionSpec::new("close"),
      ActionSpec::new("set_value", arg=Text, ret=Text),
    ],
  }
}

///|
pub fn data_table_spec() -> ComponentSpec {
  {
    name: "ui-kit::DataTable",
    js_name: "DataTable",
    meta: ComponentMeta::new(
      role="table",
      states=["selected", "sorted"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("table-root", part_key="table.root", role="table"),
      SlotSpec::new("table-header", part_key="table.header", role="rowgroup"),
      SlotSpec::new("table-row", part_key="table.row", role="row"),
    ],
    props: [
      PropSpec::value("columns", ty=Structured("DataTableColumn[]")),
      PropSpec::value("rows", ty=Structured("DataTableRow[]")),
      PropSpec::value("selected_id", ty=Text),
      PropSpec::value("sort_column", ty=Text),
      PropSpec::value("sort_dir", ty=Text),
    ],
    events: [
      EventSpec::new("sort", payload=Text),
      EventSpec::new("select", payload=Text),
    ],
    actions: [ActionSpec::new("select", arg=Text, ret=Text)],
  }
}

///|
pub fn tree_view_spec() -> ComponentSpec {
  {
    name: "ui-kit::TreeView",
    js_name: "TreeView",
    meta: ComponentMeta::new(
      role="tree",
      states=["selected", "expanded", "focus-visible"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new("tree-root", part_key="tree.root", role="tree"),
      SlotSpec::new("tree-row", part_key="tree.row", role="treeitem"),
    ],
    props: [
      PropSpec::value("rows", ty=Structured("TreeRowItem[]")),
      PropSpec::value("selected_id", ty=Text),
    ],
    events: [
      EventSpec::new("toggle", payload=Text),
      EventSpec::new("select", payload=Text),
    ],
    actions: [
      ActionSpec::new("select", arg=Text, ret=Text),
      ActionSpec::new("toggle", arg=Text, ret=Bool),
    ],
  }
}

///|
/// P6a batch 3: remaining stateful composites & presentational catalog entries.
pub fn alert_dialog_spec() -> ComponentSpec {
  {
    name: "ui-kit::AlertDialog",
    js_name: "AlertDialog",
    meta: ComponentMeta::new(
      role="alertdialog",
      states=["open"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new(
        "alertdialog-backdrop",
        part_key="alertdialog.backdrop",
        role="presentation",
      ),
      SlotSpec::new(
        "alertdialog-panel",
        part_key="alertdialog.panel",
        role="alertdialog",
      ),
    ],
    props: [
      PropSpec::value("open", ty=Bool),
      PropSpec::value("title", ty=Text),
      PropSpec::value("description", ty=Text),
      PropSpec::value("confirm_label", ty=Text),
      PropSpec::value("cancel_label", ty=Text),
      PropSpec::value("destructive", ty=Bool),
      PropSpec::value("close_on_backdrop", ty=Bool),
    ],
    events: [EventSpec::new("confirm"), EventSpec::new("cancel")],
    actions: [
      ActionSpec::new("open", ret=Bool),
      ActionSpec::new("close", ret=Bool),
      ActionSpec::new("confirm", ret=Bool),
      ActionSpec::new("cancel", ret=Bool),
    ],
  }
}

///|
pub fn terminal_view_spec() -> ComponentSpec {
  {
    name: "ui-kit::TerminalView",
    js_name: "TerminalView",
    meta: ComponentMeta::new(role="region", states=[], focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new("terminal-root", part_key="terminal.root", role="region"),
      SlotSpec::new("terminal-buffer", part_key="terminal.buffer"),
    ],
    props: [
      PropSpec::value("title", ty=Text),
      PropSpec::value("prompt", ty=Text),
      PropSpec::value("placeholder", ty=Text),
      PropSpec::value("max_lines", ty=Int),
      PropSpec::value("lines", ty=Json),
    ],
    events: [EventSpec::new("command", payload=Text), EventSpec::new("clear")],
    actions: [
      ActionSpec::new("submit_command", arg=Text, ret=Bool),
      ActionSpec::new("clear", ret=Bool),
    ],
  }
}

///|
pub fn carousel_spec() -> ComponentSpec {
  {
    name: "ui-kit::Carousel",
    js_name: "Carousel",
    meta: ComponentMeta::new(role="region", states=["selected"], focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new("carousel-root", part_key="carousel.root", role="region"),
      SlotSpec::new("carousel-viewport", part_key="carousel.viewport"),
    ],
    props: [
      PropSpec::value("active_index", ty=Int),
      PropSpec::value("looping", ty=Bool),
      PropSpec::value("show_dots", ty=Bool),
      PropSpec::slot("children"),
    ],
    events: [EventSpec::new("change", payload=Int)],
    actions: [
      ActionSpec::new("next", ret=Int),
      ActionSpec::new("prev", ret=Int),
      ActionSpec::new("select", arg=Int, ret=Int),
    ],
  }
}

///|
pub fn collapsing_header_spec() -> ComponentSpec {
  {
    name: "ui-kit::CollapsingHeader",
    js_name: "CollapsingHeader",
    meta: ComponentMeta::new(role="banner", states=[], focusable=false),
    layer: Core,
    slots: [
      SlotSpec::new(
        "collapsing-header-root",
        part_key="collapsing_header.root",
        role="banner",
      ),
    ],
    props: [
      PropSpec::value("title", ty=Text),
      PropSpec::value("subtitle", ty=Text),
      PropSpec::value("scroll_offset", ty=Float),
      PropSpec::value("expanded_height", ty=Float),
      PropSpec::value("collapsed_height", ty=Float),
      PropSpec::value("collapse_range", ty=Float),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn hover_card_spec() -> ComponentSpec {
  {
    name: "ui-kit::HoverCard",
    js_name: "HoverCard",
    meta: ComponentMeta::new(role="dialog", states=["open"], focusable=false),
    layer: Core,
    slots: [
      SlotSpec::new(
        "hovercard-panel",
        part_key="hovercard.panel",
        role="dialog",
      ),
    ],
    props: [
      PropSpec::value("open", ty=Bool),
      PropSpec::value("title", ty=Text),
      PropSpec::value("description", ty=Text),
      PropSpec::value("placement", ty=Text),
      PropSpec::slot("trigger"),
    ],
    events: [EventSpec::new("open_change", payload=Bool)],
    actions: [
      ActionSpec::new("open", ret=Bool),
      ActionSpec::new("close", ret=Bool),
    ],
  }
}

///|
pub fn menu_bar_spec() -> ComponentSpec {
  {
    name: "ui-kit::MenuBar",
    js_name: "MenuBar",
    meta: ComponentMeta::new(role="menubar", states=["open"], focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new("menubar-root", part_key="menubar.root", role="menubar"),
      SlotSpec::new("menubar-item", part_key="menubar.item", role="menuitem"),
    ],
    props: [
      PropSpec::value("menus", ty=Json),
      PropSpec::value("active_menu", ty=Text),
    ],
    events: [EventSpec::new("select", payload=Text)],
    actions: [
      ActionSpec::new("open_menu", arg=Text, ret=Text),
      ActionSpec::new("close", ret=Bool),
      ActionSpec::new("select", arg=Text, ret=Text),
    ],
  }
}

///|
pub fn object_inspector_spec() -> ComponentSpec {
  {
    name: "ui-kit::ObjectInspector",
    js_name: "ObjectInspector",
    meta: ComponentMeta::new(role="tree", states=["expanded"], focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new("inspector-root", part_key="inspector.root", role="tree"),
      SlotSpec::new("inspector-row", part_key="inspector.row", role="treeitem"),
    ],
    props: [
      PropSpec::value("query", ty=Text),
      PropSpec::value("limit", ty=Int),
      PropSpec::value("hide_root", ty=Bool),
      PropSpec::value("expanded_ids", ty=Json),
    ],
    events: [
      EventSpec::new("copy_path", payload=Text),
      EventSpec::new("load_lazy", payload=Text),
    ],
    actions: [
      ActionSpec::new("toggle", arg=Text, ret=Bool),
      ActionSpec::new("expand", arg=Text, ret=Bool),
      ActionSpec::new("collapse", arg=Text, ret=Bool),
    ],
  }
}

///|
pub fn collapsible_spec() -> ComponentSpec {
  {
    name: "ui-kit::Collapsible",
    js_name: "Collapsible",
    meta: ComponentMeta::new(
      role="region",
      states=["open", "disabled"],
      focusable=true,
    ),
    layer: Core,
    slots: [
      SlotSpec::new(
        "collapsible-root",
        part_key="collapsible.root",
        role="region",
      ),
      SlotSpec::new(
        "collapsible-trigger",
        part_key="accordion.trigger",
        role="button",
      ),
      SlotSpec::new("collapsible-content", part_key="collapsible.content"),
    ],
    props: [
      PropSpec::value("title", ty=Text),
      PropSpec::value("subtitle", ty=Text),
      PropSpec::value("open", ty=Bool),
      PropSpec::value("disabled", ty=Bool),
      PropSpec::slot("children"),
    ],
    events: [EventSpec::new("change", payload=Bool)],
    actions: [
      ActionSpec::new("toggle", ret=Bool),
      ActionSpec::new("open", ret=Bool),
      ActionSpec::new("close", ret=Bool),
    ],
  }
}

///|
pub fn number_roller_spec() -> ComponentSpec {
  {
    name: "ui-kit::NumberRoller",
    js_name: "NumberRoller",
    meta: ComponentMeta::new(role="status", states=[], focusable=false),
    layer: Core,
    slots: [
      SlotSpec::new("roller-root", part_key="roller.root", role="status"),
      SlotSpec::new("roller-digit", part_key="roller.digit"),
    ],
    props: [
      PropSpec::value("value", ty=Int),
      PropSpec::value("prefix", ty=Text),
      PropSpec::value("suffix", ty=Text),
      PropSpec::value("grouping", ty=Bool),
      PropSpec::value("slot_height", ty=Float),
      PropSpec::value("font_size", ty=Float),
    ],
    events: [],
    actions: [ActionSpec::new("set_value", arg=Int, ret=Int)],
  }
}

///|
pub fn chip_spec() -> ComponentSpec {
  {
    name: "ui-kit::Chip",
    js_name: "Chip",
    meta: ComponentMeta::new(role="button", states=["selected"], focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new("chip-root", part_key="chip.root", role="button"),
      SlotSpec::new("chip-label", part_key="chip.label"),
    ],
    props: [
      PropSpec::value("label", ty=Text),
      PropSpec::value("selected", ty=Bool),
    ],
    events: [EventSpec::new("press"), EventSpec::new("change", payload=Bool)],
    actions: [ActionSpec::new("press"), ActionSpec::new("toggle", ret=Bool)],
  }
}

///|
pub fn spinner_spec() -> ComponentSpec {
  {
    name: "ui-kit::Spinner",
    js_name: "Spinner",
    meta: ComponentMeta::new(role="status", states=[], focusable=false),
    layer: Core,
    slots: [SlotSpec::new("spinner-row", part_key="spinner.row", role="status")],
    props: [PropSpec::value("label", ty=Text), PropSpec::value("size", ty=Int)],
    events: [],
    actions: [],
  }
}

///|
pub fn stat_card_spec() -> ComponentSpec {
  {
    name: "ui-kit::StatCard",
    js_name: "StatCard",
    meta: ComponentMeta::new(role="region", states=[], focusable=false),
    layer: Core,
    slots: [
      SlotSpec::new("statcard-root", part_key="statcard.root", role="region"),
      SlotSpec::new("statcard-title", part_key="statcard.title"),
      SlotSpec::new("statcard-value", part_key="statcard.value"),
    ],
    props: [
      PropSpec::value("title", ty=Text),
      PropSpec::value("value", ty=Text),
      PropSpec::value("accent", ty=Int),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn key_value_table_spec() -> ComponentSpec {
  {
    name: "ui-kit::KeyValueTable",
    js_name: "KeyValueTable",
    meta: ComponentMeta::new(role="table", states=[], focusable=false),
    layer: Core,
    slots: [
      SlotSpec::new("kvtable-root", part_key="kvtable.root", role="table"),
      SlotSpec::new("kvtable-row", part_key="kvtable.row", role="row"),
    ],
    props: [PropSpec::value("rows", ty=Json)],
    events: [],
    actions: [],
  }
}

///|
pub fn link_view_spec() -> ComponentSpec {
  {
    name: "ui-kit::LinkView",
    js_name: "LinkView",
    meta: ComponentMeta::new(role="link", states=["disabled"], focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new("link-root", part_key="link.root", role="link"),
      SlotSpec::new("link-label", part_key="link.label"),
    ],
    props: [
      PropSpec::value("label", ty=Text),
      PropSpec::value("href", ty=Text),
      PropSpec::value("kind", ty=Text),
      PropSpec::value("disabled", ty=Bool),
      PropSpec::value("current", ty=Bool),
    ],
    events: [EventSpec::new("press")],
    actions: [ActionSpec::new("press")],
  }
}

///|
pub fn avatar_group_spec() -> ComponentSpec {
  {
    name: "ui-kit::AvatarGroup",
    js_name: "AvatarGroup",
    meta: ComponentMeta::new(role="group", states=[], focusable=false),
    layer: Core,
    slots: [
      SlotSpec::new(
        "avatargroup-root",
        part_key="avatargroup.root",
        role="group",
      ),
      SlotSpec::new("avatargroup-overflow", part_key="avatargroup.overflow"),
    ],
    props: [
      PropSpec::value("items", ty=Json),
      PropSpec::value("max_visible", ty=Int),
      PropSpec::value("size", ty=Float),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn glass_card_spec() -> ComponentSpec {
  {
    name: "ui-kit::GlassCard",
    js_name: "GlassCard",
    meta: ComponentMeta::new(role="region", states=[], focusable=false),
    layer: Core,
    slots: [
      SlotSpec::new("glasscard-root", part_key="glasscard.root", role="region"),
      SlotSpec::new("glasscard-title", part_key="glasscard.title"),
    ],
    props: [
      PropSpec::value("title", ty=Text),
      PropSpec::value("subtitle", ty=Text),
      PropSpec::slot("children"),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn aspect_ratio_box_spec() -> ComponentSpec {
  {
    name: "ui-kit::AspectRatioBox",
    js_name: "AspectRatioBox",
    meta: ComponentMeta::new(role="region", states=[], focusable=false),
    layer: Core,
    slots: [
      SlotSpec::new(
        "aspectratio-root",
        part_key="aspectratio.root",
        role="region",
      ),
    ],
    props: [
      PropSpec::value("ratio", ty=Float),
      PropSpec::value("width", ty=Float),
      PropSpec::slot("children"),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn shortcut_sheet_spec() -> ComponentSpec {
  {
    name: "ui-kit::ShortcutSheet",
    js_name: "ShortcutSheet",
    meta: ComponentMeta::new(role="dialog", states=["open"], focusable=true),
    layer: Core,
    slots: [
      SlotSpec::new(
        "shortcutsheet-panel",
        part_key="shortcutsheet.panel",
        role="dialog",
      ),
      SlotSpec::new("shortcutsheet-row", part_key="shortcutsheet.row"),
    ],
    props: [
      PropSpec::value("open", ty=Bool),
      PropSpec::value("title", ty=Text),
      PropSpec::value("entries", ty=Json),
    ],
    events: [EventSpec::new("dismiss")],
    actions: [
      ActionSpec::new("open", ret=Bool),
      ActionSpec::new("close", ret=Bool),
    ],
  }
}

///|
pub fn nav_stack_spec() -> ComponentSpec {
  {
    name: "ui-kit::NavStack",
    js_name: "NavStack",
    meta: ComponentMeta::new(
      role="navigation",
      states=["can-back"],
      focusable=false,
    ),
    layer: Navigation,
    slots: [
      SlotSpec::new("nav-stack-header", part_key="nav.header", role="banner"),
      SlotSpec::new("nav-stack-content", part_key="nav.content", role="region"),
      SlotSpec::new("header_leading", part_key="nav.header"),
      SlotSpec::new("header_trailing", part_key="nav.header"),
    ],
    props: [
      PropSpec::value("title", ty=Text),
      PropSpec::value("subtitle", ty=Text),
      PropSpec::value("back_label", ty=Text),
      PropSpec::value("can_back", ty=Bool),
      PropSpec::value("header_hidden", ty=Bool),
      PropSpec::value("large_title", ty=Bool),
      PropSpec::value("active_key", ty=Text),
    ],
    events: [EventSpec::new("back"), EventSpec::new("pop_to_root")],
    actions: [ActionSpec::new("pop"), ActionSpec::new("pop_to_root")],
  }
}

///|
pub fn nav_screen_spec() -> ComponentSpec {
  {
    name: "ui-kit::NavScreen",
    js_name: "NavScreen",
    meta: ComponentMeta::new(role="region", states=["active"], focusable=false),
    layer: Navigation,
    slots: [
      SlotSpec::new("nav-screen-body", part_key="nav.screen", role="region"),
    ],
    props: [
      PropSpec::value("screen_key", ty=Text),
      PropSpec::value("title", ty=Text),
      PropSpec::value("subtitle", ty=Text),
      PropSpec::value("header_hidden", ty=Bool),
      PropSpec::value("active", ty=Bool),
    ],
    events: [],
    actions: [],
  }
}

///|
pub fn nav_tabs_spec() -> ComponentSpec {
  {
    name: "ui-kit::NavTabs",
    js_name: "NavTabs",
    meta: ComponentMeta::new(
      role="navigation",
      states=["active"],
      focusable=true,
    ),
    layer: Navigation,
    slots: [
      SlotSpec::new("nav-tabs-bar", part_key="nav.tabs", role="tablist"),
      SlotSpec::new("nav-tabs-content", part_key="nav.content", role="tabpanel"),
    ],
    props: [
      PropSpec::value("items", ty=Structured("SelectOption[]")),
      PropSpec::value("active", ty=Text),
      PropSpec::value("placement", ty=Text),
    ],
    events: [EventSpec::new("change", payload=Text)],
    actions: [ActionSpec::new("select", arg=Text, ret=Text)],
  }
}

///|
pub fn nav_split_spec() -> ComponentSpec {
  {
    name: "ui-kit::NavSplit",
    js_name: "NavSplit",
    meta: ComponentMeta::new(
      role="navigation",
      states=["sidebar-open", "trailing-open"],
      focusable=false,
    ),
    layer: Navigation,
    slots: [
      SlotSpec::new("sidebar", part_key="nav.sidebar", role="complementary"),
      SlotSpec::new("trailing", part_key="nav.trailing", role="complementary"),
      SlotSpec::new("toolbar", part_key="nav.toolbar", role="toolbar"),
    ],
    props: [
      PropSpec::value("sidebar_open", ty=Bool),
      PropSpec::value("sidebar_width", ty=Float),
      PropSpec::value("trailing_open", ty=Bool),
      PropSpec::value("trailing_width", ty=Float),
      PropSpec::value("title", ty=Text),
    ],
    events: [
      EventSpec::new("sidebar_open_change", payload=Bool),
      EventSpec::new("trailing_open_change", payload=Bool),
    ],
    actions: [
      ActionSpec::new("toggle_sidebar", ret=Bool),
      ActionSpec::new("toggle_trailing", ret=Bool),
    ],
  }
}

///|
/// Return all 4 Navigation container `ComponentSpec` definitions (`layer: Navigation`).
pub fn nav_component_specs() -> Array[ComponentSpec] {
  [nav_stack_spec(), nav_screen_spec(), nav_tabs_spec(), nav_split_spec()]
}

///|
/// Return all 74 `ComponentSpec` definitions (61 Core + 4 Navigation + 9 Layer 3 Widgets).
pub fn all_component_specs() -> Array[ComponentSpec] {
  let specs : Array[ComponentSpec] = [
    button_spec(),
    badge_spec(),
    card_spec(),
    switch_spec(),
    segmented_control_spec(),
    stepper_control_spec(),
    number_input_spec(),
    secure_field_spec(),
    otp_input_spec(),
    calendar_grid_spec(),
    date_picker_spec(),
    time_field_spec(),
    color_picker_spec(),
    emoji_picker_spec(),
    alert_dialog_spec(),
    terminal_view_spec(),
    carousel_spec(),
    collapsing_header_spec(),
    hover_card_spec(),
    menu_bar_spec(),
    object_inspector_spec(),
    collapsible_spec(),
    number_roller_spec(),
    chip_spec(),
    spinner_spec(),
    stat_card_spec(),
    key_value_table_spec(),
    link_view_spec(),
    avatar_group_spec(),
    glass_card_spec(),
    aspect_ratio_box_spec(),
    shortcut_sheet_spec(),
    checkbox_spec(),
    tabs_spec(),
    input_spec(),
    textarea_spec(),
    field_spec(),
    slider_spec(),
    progress_spec(),
    separator_spec(),
    callout_spec(),
    skeleton_spec(),
    avatar_spec(),
    kbd_spec(),
    radio_group_spec(),
    toggle_group_spec(),
    accordion_spec(),
    dialog_spec(),
    sheet_spec(),
    popover_spec(),
    tooltip_spec(),
    menu_spec(),
    select_spec(),
    toast_spec(),
    breadcrumb_spec(),
    pagination_spec(),
    empty_state_spec(),
    combobox_spec(),
    command_palette_spec(),
    data_table_spec(),
    tree_view_spec(),
    nav_stack_spec(),
    nav_screen_spec(),
    nav_tabs_spec(),
    nav_split_spec(),
  ]
  for w in widget_component_specs() {
    specs.push(w)
  }
  specs
}

///|
let component_spec_index : Ref[Map[String, ComponentSpec]?] = { val: None, }

///|
fn get_component_spec_index() -> Map[String, ComponentSpec] {
  match component_spec_index.val {
    Some(m) => m
    None => {
      let specs = all_component_specs()
      let m : Map[String, ComponentSpec] = Map([], capacity=specs.length())
      for s in specs {
        if !m.contains(s.js_name) {
          m[s.js_name] = s
        }
      }
      component_spec_index.val = Some(m)
      m
    }
  }
}

///|
pub fn find_component_spec(js_name : String) -> ComponentSpec? {
  get_component_spec_index().get(js_name)
}

///|
/// Return the deduplicated, deterministically sorted list of all canonical
/// snake_case action names declared across all `ComponentSpec` definitions.
pub fn all_canonical_actions() -> Array[String] {
  let out : Array[String] = []
  for s in all_component_specs() {
    for a in s.action_specs() {
      if !out.contains(a.name) {
        out.push(a.name)
      }
    }
  }
  out.sort()
  out
}

///|
/// Serialize the entire component catalog as structured JSON (for codegen & AI agent skills).
pub fn component_catalog_json() -> Json {
  Json::array(all_component_specs().map(fn(s) { s.to_json() }))
}
