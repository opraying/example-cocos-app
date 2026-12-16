///|
/// Category of geometry defect detected by `UiHostSession::audit_layout_tree`.
#derive(Eq, Debug)
pub(all) enum LayoutAuditIssueKind {
  NonFiniteGeometry
  NegativeSize
  ZeroSizeLeaf
  OutOfBoundsChild
}

///|
pub impl Show for LayoutAuditIssueKind with fn output(self, logger) {
  match self {
    NonFiniteGeometry => logger.write_string("non_finite_geometry")
    NegativeSize => logger.write_string("negative_size")
    ZeroSizeLeaf => logger.write_string("zero_size_leaf")
    OutOfBoundsChild => logger.write_string("out_of_bounds_child")
  }
}

///|
/// A single geometry audit finding produced by `UiHostSession::audit_layout_tree`.
#derive(Eq, Debug)
pub(all) struct LayoutAuditIssue {
  kind : LayoutAuditIssueKind
  node_id : Int32
  parent_id : Int32
  node_kind : @UiHostCore.NativeKind
  testid : String
  detail : String
  rect : @Taffy.Rect
}

///|
/// Summary report returned by `UiHostSession::audit_layout_tree`.
#derive(Eq, Debug)
pub(all) struct LayoutAuditReport {
  total_nodes : Int32
  audited_nodes : Int32
  non_finite_count : Int32
  negative_size_count : Int32
  zero_size_leaf_count : Int32
  out_of_bounds_count : Int32
  issues : Array[LayoutAuditIssue]
}

///|
/// Return `true` when one or more geometry issues were detected.
pub fn LayoutAuditReport::has_issues(self : LayoutAuditReport) -> Bool {
  !self.issues.is_empty()
}

///|
/// Return the total number of detected layout audit issues.
pub fn LayoutAuditReport::issue_count(self : LayoutAuditReport) -> Int32 {
  self.issues.length()
}

///|
/// Format a concise single-line summary suitable for `--audit-layout` CI gates.
pub fn LayoutAuditReport::format_summary(self : LayoutAuditReport) -> String {
  "total=\{self.total_nodes} audited=\{self.audited_nodes} issues=\{self.issues.length()} non_finite=\{self.non_finite_count} negative=\{self.negative_size_count} zero_leaf=\{self.zero_size_leaf_count} out_of_bounds=\{self.out_of_bounds_count}"
}

///|
fn is_finite_f64(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn is_rect_finite(rect : @Taffy.Rect) -> Bool {
  is_finite_f64(rect.x) &&
  is_finite_f64(rect.y) &&
  is_finite_f64(rect.w) &&
  is_finite_f64(rect.h)
}

///|
fn[Node] host_node_testid(live : HostNode[Node]) -> String {
  match live.props.get("testid") {
    Some(TestId(tid)) => tid
    _ => ""
  }
}

///|
fn[Node] is_host_node_hidden(live : HostNode[Node]) -> Bool {
  if live.disposed {
    return true
  }
  match live.committed_visuals {
    Some(vis) if vis.view.hidden => return true
    _ => ()
  }
  match live.resolved_layout {
    Some(rl) if rl.display == DisplayNone => return true
    _ => ()
  }
  false
}

///|
fn[Node] is_auditable_visible_leaf(
  live : HostNode[Node],
  rect : @Taffy.Rect,
) -> Bool {
  if !live.children.is_empty() {
    return false
  }
  match live.kind {
    Spacer
    | Root
    | VStack
    | HStack
    | ZStack
    | Grid
    | Scroll
    | Popover
    | Form
    | Landmark(_)
    | Link
    | RowButton => false
    RefreshControl =>
      match live.props.get("checked") {
        Some(Checked(true)) => true
        _ => false
      }
    Label | Paragraph | Heading(_) => {
      let has_text = match live.props.get("text") {
        Some(Text(s)) => !s.is_empty()
        _ => false
      }
      let has_rich = !live.last_rich_resolved.is_empty() ||
        (match live.props.get("custom:__rich_runs") {
          Some(CustomProp(_, Str(s))) => !s.is_empty()
          _ => false
        })
      has_text || has_rich || (rect.w <= 0.0 && rect.h <= 0.0)
    }
    Icon => {
      let has_sym = match live.props.get("symbol") {
        Some(Symbol(s)) => !s.is_empty()
        _ => false
      }
      has_sym || (rect.w <= 0.0 && rect.h <= 0.0)
    }
    Image
    | Button
    | Checkbox
    | Switch
    | Segmented
    | MenuButton
    | SearchField
    | TextField
    | Slider
    | Progress
    | Divider
    | Custom(_) => true
  }
}

///|
/// Audit computed `@Taffy.LayoutTree` geometry across all visible nodes in this session.
///
/// Checks:
/// - `NonFiniteGeometry`: `NaN` or `Inf` in `x`, `y`, `w`, or `h`
/// - `NegativeSize`: `w < 0.0` or `h < 0.0`
/// - `ZeroSizeLeaf`: visible leaf widgets whose computed width or height is `<= 0.0`
/// - `OutOfBoundsChild`: visible children extending beyond their parent bounds by `> tolerance`
pub fn[Node] UiHostSession::audit_layout_tree(
  self : UiHostSession[Node],
  tolerance~ : Double = 1.0,
) -> LayoutAuditReport {
  let issues : Array[LayoutAuditIssue] = []
  if self.disposed.val {
    return {
      total_nodes: 0,
      audited_nodes: 0,
      non_finite_count: 0,
      negative_size_count: 0,
      zero_size_leaf_count: 0,
      out_of_bounds_count: 0,
      issues,
    }
  }
  let eff_tol = if is_finite_f64(tolerance) && tolerance >= 0.0 {
    tolerance
  } else {
    1.0
  }
  let (vw, vh, _) = (self.host.viewport_size)()
  let root_bounds : (Double, Double)? = if is_finite_f64(vw) &&
    is_finite_f64(vh) &&
    vw >= 0.0 &&
    vh >= 0.0 {
    Some((vw, vh))
  } else {
    None
  }
  let mut total_nodes = 0
  let mut audited_nodes = 0
  let mut non_finite_count = 0
  let mut negative_size_count = 0
  let mut zero_size_leaf_count = 0
  let mut out_of_bounds_count = 0

  fn walk(
    children : Array[HostNode[Node]],
    parent_id : Int32,
    parent_kind : @UiHostCore.NativeKind,
    parent_bounds : (Double, Double)?,
    parent_scroll_size : (Double, Double)?,
    parent_popover_size : (Double, Double)?,
  ) {
    for live in children {
      if is_host_node_hidden(live) {
        continue
      }
      total_nodes += 1
      let tid = host_node_testid(live)
      let mut child_parent_bounds : (Double, Double)? = None
      match live.last_frame {
        Some(rect) => {
          audited_nodes += 1
          if !is_rect_finite(rect) {
            non_finite_count += 1
            issues.push({
              kind: NonFiniteGeometry,
              node_id: live.id,
              parent_id,
              node_kind: live.kind,
              testid: tid,
              detail: "non-finite frame (\{rect.x}, \{rect.y}, \{rect.w}, \{rect.h})",
              rect,
            })
          } else {
            if rect.w < 0.0 || rect.h < 0.0 {
              negative_size_count += 1
              issues.push({
                kind: NegativeSize,
                node_id: live.id,
                parent_id,
                node_kind: live.kind,
                testid: tid,
                detail: "negative size w=\{rect.w} h=\{rect.h}",
                rect,
              })
            } else {
              child_parent_bounds = Some((rect.w, rect.h))
            }
            if is_auditable_visible_leaf(live, rect) &&
              (rect.w <= 0.0 || rect.h <= 0.0) {
              zero_size_leaf_count += 1
              issues.push({
                kind: ZeroSizeLeaf,
                node_id: live.id,
                parent_id,
                node_kind: live.kind,
                testid: tid,
                detail: "zero-size visible leaf \{live.kind} (\{rect.w}x\{rect.h})",
                rect,
              })
            }
            let effective_bounds : (Double, Double)? = match parent_kind {
              Popover => parent_popover_size
              Scroll =>
                if live.props.get("sticky") is Some(Sticky(true)) {
                  None
                } else {
                  match (parent_bounds, parent_scroll_size) {
                    (Some((pw, ph)), Some((sw, sh))) =>
                      Some((pw.max(sw), ph.max(sh)))
                    (None, Some((sw, sh))) => Some((sw, sh))
                    (Some((pw, ph)), None) => Some((pw, ph))
                    (None, None) => None
                  }
                }
              _ => parent_bounds
            }
            match effective_bounds {
              Some((pw, ph)) =>
                if is_finite_f64(pw) &&
                  is_finite_f64(ph) &&
                  pw >= 0.0 &&
                  ph >= 0.0 &&
                  (
                    rect.x < -eff_tol ||
                    rect.y < -eff_tol ||
                    rect.x + rect.w > pw + eff_tol ||
                    rect.y + rect.h > ph + eff_tol
                  ) {
                  out_of_bounds_count += 1
                  issues.push({
                    kind: OutOfBoundsChild,
                    node_id: live.id,
                    parent_id,
                    node_kind: live.kind,
                    testid: tid,
                    detail: "child rect (\{rect.x}, \{rect.y}, \{rect.w}, \{rect.h}) exceeds parent (\{pw}x\{ph})",
                    rect,
                  })
                }
              None => ()
            }
          }
        }
        None => ()
      }
      let recurse_children = match live.kind {
        Popover => live.props.get("open") is Some(Open(true))
        _ => true
      }
      if recurse_children && !live.children.is_empty() {
        walk(
          live.children,
          live.id,
          live.kind,
          child_parent_bounds,
          live.last_scroll_size,
          live.last_popover_size,
        )
      }
    }
  }

  walk(
    self.root_live.children,
    self.root_live.id,
    Root,
    root_bounds,
    None,
    None,
  )
  {
    total_nodes,
    audited_nodes,
    non_finite_count,
    negative_size_count,
    zero_size_leaf_count,
    out_of_bounds_count,
    issues,
  }
}
