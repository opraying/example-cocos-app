///|
/// Platform-neutral layout & presentation geometry audit report types (`--audit-layout`).

///|
/// Geometry sample for a single mounted node comparing computed, unrounded, and presented frames.
#derive(Eq, Debug)
pub(all) struct GeometrySample {
  id : Int32
  kind_name : String
  virtual_native : Bool
  computed : Rect
  unrounded : Rect
  presented : Rect?
  dx : Double
  dy : Double
  dw : Double
  dh : Double
  max_delta : Double
}

///|
/// Aggregate computed vs. presented layout geometry diff report.
#derive(Eq, Debug)
pub(all) struct GeometryDiffReport {
  total_nodes : Int32
  audited_nodes : Int32
  mismatched_count : Int32
  max_delta : Double
  tolerance : Double
  diffs : Array[GeometrySample]
}

///|
/// Format a human-readable summary line for `GeometryDiffReport`.
pub fn GeometryDiffReport::format_summary(self : GeometryDiffReport) -> String {
  "audit-layout: total=\{self.total_nodes} audited=\{self.audited_nodes} mismatched=\{self.mismatched_count} max_delta=\{self.max_delta} tol=\{self.tolerance}"
}

///|
/// Structured Tier-1 layout tree audit issue (`scrollport_crush`, `collapsed_box`,
/// `text_clip`, `sibling_overlap`, `native_drift`).
#derive(Eq, Debug)
pub(all) struct LayoutAuditIssue {
  kind : String
  node_id : Int32
  parent_id : Int32
  detail : String
  rect : Rect
}

///|
/// Aggregate Tier-1 layout tree audit report (`--audit-layout`).
#derive(Eq, Debug)
pub(all) struct LayoutTreeAuditReport {
  total_nodes : Int32
  scrollport_crush_count : Int32
  collapsed_box_count : Int32
  text_clip_count : Int32
  sibling_overlap_count : Int32
  native_drift_count : Int32
  issues : Array[LayoutAuditIssue]
}

///|
/// Return `true` when the audit report contains any detected issues.
pub fn LayoutTreeAuditReport::has_issues(self : LayoutTreeAuditReport) -> Bool {
  self.issues.length() > 0
}

///|
/// Format a human-readable summary line for `LayoutTreeAuditReport`.
pub fn LayoutTreeAuditReport::format_summary(
  self : LayoutTreeAuditReport,
) -> String {
  "audit-layout-tree: total=\{self.total_nodes} issues=\{self.issues.length()} scrollport_crush=\{self.scrollport_crush_count} collapsed_box=\{self.collapsed_box_count} text_clip=\{self.text_clip_count} sibling_overlap=\{self.sibling_overlap_count} native_drift=\{self.native_drift_count}"
}

///|
/// Serialize `LayoutTreeAuditReport` as a compact JSON string for CLI `--audit-layout`.
pub fn LayoutTreeAuditReport::to_json_string(
  self : LayoutTreeAuditReport,
) -> String {
  let issue_json : Array[Json] = []
  for iss in self.issues {
    issue_json.push(
      Json::object({
        "kind": Json::string(iss.kind),
        "node_id": Json::number(iss.node_id.to_double()),
        "parent_id": Json::number(iss.parent_id.to_double()),
        "detail": Json::string(iss.detail),
        "rect": Json::object({
          "x": Json::number(iss.rect.x),
          "y": Json::number(iss.rect.y),
          "w": Json::number(iss.rect.w),
          "h": Json::number(iss.rect.h),
        }),
      }),
    )
  }
  Json::object({
    "total_nodes": Json::number(self.total_nodes.to_double()),
    "issue_count": Json::number(self.issues.length().to_double()),
    "scrollport_crush": Json::number(self.scrollport_crush_count.to_double()),
    "collapsed_box": Json::number(self.collapsed_box_count.to_double()),
    "text_clip": Json::number(self.text_clip_count.to_double()),
    "sibling_overlap": Json::number(self.sibling_overlap_count.to_double()),
    "native_drift": Json::number(self.native_drift_count.to_double()),
    "issues": Json::array(issue_json),
  }).stringify()
}
