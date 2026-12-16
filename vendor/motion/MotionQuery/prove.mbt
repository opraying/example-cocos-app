///|
/// How serious a failed check is. A warning does not fail the report.
#derive(Eq, Debug)
pub(all) enum Severity {
  Error
  Warning
}

///|
/// A named predicate over one core frame, checked across a time span.
pub(all) enum Holds {
  Frame(Pred)
  Span(TimePred)
}

///|
pub(all) struct NamedCheck {
  label : String
  severity : Severity
  holds : Holds
}

///|
/// Where a check does not hold. `precision` is the bisection tolerance in
/// seconds used to place the edges, the same role as motionir's counterexample
/// precision. The trace itself stays the caller's `Trace`.
#derive(Eq, Debug)
pub(all) struct Counterexample {
  during : Array[Interval]
  precision : Double
}

///|
/// Result of proving one check over `[0, until]`.
#derive(Eq, Debug)
pub(all) enum Outcome {
  Pass(label~ : String, severity~ : Severity)
  Fail(
    label~ : String,
    severity~ : Severity,
    message~ : String,
    counterexample~ : Counterexample,
  )
}

///|
pub(all) struct ProveReport {
  ok : Bool
  pass : Int32
  fail : Int32
  outcomes : Array[Outcome]
}

///|
/// Prove one check on the sampled intervals of `trace`.
///
/// This is the motionir `proveCheck` shape on our `(scene, events, t)` trace:
/// the predicate is not lowered to a knot solver. Edges come from the grid
/// and bisection already used by `intervals`.
pub fn prove_check(
  trace : Trace,
  until : Double,
  item : NamedCheck,
  step~ : Double = 1.0 / 240.0,
  precision~ : Double = 1.0e-6,
) -> Outcome {
  let (ok, bad) = match item.holds {
    Frame(pred) => check(trace, until, pred, step~, precision~)
    Span(pred) => check_at(trace, until, pred, step~, precision~)
  }
  if ok {
    Pass(label=item.label, severity=item.severity)
  } else {
    Fail(
      label=item.label,
      severity=item.severity,
      message="\{item.label} fails on \{bad.length()} interval(s)",
      counterexample={ during: bad, precision, },
    )
  }
}

///|
/// Prove every check. `ok` is false only when an error-severity check fails.
pub fn prove(
  trace : Trace,
  until : Double,
  checks : Array[NamedCheck],
  step~ : Double = 1.0 / 240.0,
  precision~ : Double = 1.0e-6,
) -> ProveReport {
  let outcomes = checks.map(c => prove_check(trace, until, c, step~, precision~))
  let mut pass = 0
  let mut fail = 0
  let mut ok = true
  for o in outcomes {
    match o {
      Pass(_) => pass += 1
      Fail(severity~, ..) => {
        fail += 1
        if severity is Error {
          ok = false
        }
      }
    }
  }
  { ok, pass, fail, outcomes, }
}

///|
#derive(Eq)
priv enum VariantValue {
  Flag(Bool)
  Number(Double)
  Choice(Int32, String)
}

///|
priv struct Variant {
  input : Int32
  name : String
  value : VariantValue
}

///|
fn variant_domains(scene : @MotionCore.Scene) -> Array[Array[Variant]] {
  let axes = []
  for i, input in scene.inputs {
    let vals : Array[Variant] = []
    match input.kind {
      BoolIn(init) => {
        vals.push({ input: i, name: input.name, value: Flag(init), })
        vals.push({ input: i, name: input.name, value: Flag(!init), })
      }
      NumberIn(min~, max~, init~, ..) => {
        let mid = (min + max) / 2.0
        let samples = [init, min, max, mid]
        for v in samples {
          if !vals.iter().any(x => x.value == Number(v)) {
            vals.push({ input: i, name: input.name, value: Number(v), })
          }
        }
      }
      ChoiceIn(names, _) =>
        for j, name in names {
          vals.push({ input: i, name: input.name, value: Choice(j, name), })
        }
      TriggerIn => ()
    }
    if !vals.is_empty() {
      axes.push(vals)
    }
  }
  axes
}

///|
fn variant_label(v : Variant) -> String {
  match v.value {
    Flag(b) => "\{v.name}=\{b}"
    Number(x) => "\{v.name}=\{x}"
    Choice(_, name) => "\{v.name}=\{name}"
  }
}

///|
fn variant_event(v : Variant) -> @MotionCore.Event {
  let action = match v.value {
    Flag(b) => @MotionCore.Action::SetBool(v.input, b)
    Number(x) => @MotionCore.Action::SetNumber(v.input, x)
    Choice(j, _) => @MotionCore.Action::SetChoice(v.input, j)
  }
  { at: 0.0, kind: Act(action), }
}

///|
/// Cartesian product of variant axes, capped. Above the cap, keep the first
/// value of every axis plus one-axis and two-axis deviations, like motionir.
fn variant_combos(axes : Array[Array[Variant]]) -> Array[Array[Variant]] {
  let mut total = 1
  for a in axes {
    total = total * a.length()
    if total > 24 {
      break
    }
  }
  let rows : Array[Array[Variant]] = []
  if axes.is_empty() {
    return [[]]
  }
  if total <= 24 {
    fn walk(i : Int32, cur : Array[Variant]) -> Unit {
      if i >= axes.length() {
        rows.push(cur)
        return
      }
      for v in axes[i] {
        walk(i + 1, [..cur, v])
      }
    }
    walk(0, [])
    return rows
  }
  let base = axes.map(a => a[0])
  rows.push(base)
  for i, axis in axes {
    for k in 1..<axis.length() {
      let row = base.copy()
      row[i] = axis[k]
      rows.push(row)
    }
  }
  rows
}

///|
/// Prove `checks` on the trace and on variants of the scene's inputs
/// (bool, choice, and sampled number ranges). Each variant is an event at
/// time 0 that sets that input. Labels gain the variant in brackets.
pub fn prove_variants(
  trace : Trace,
  until : Double,
  checks : Array[NamedCheck],
  step~ : Double = 1.0 / 240.0,
  precision~ : Double = 1.0e-6,
) -> ProveReport {
  let axes = variant_domains(trace.scene())
  let combos = variant_combos(axes)
  let outcomes : Array[Outcome] = []
  for combo in combos {
    let events = combo.map(variant_event)
    for e in trace.events() {
      events.push(e)
    }
    let one = Trace::new(trace.scene(), events~)
    let suffix = if combo.is_empty() {
      ""
    } else {
      " [" + combo.map(variant_label).join(", ") + "]"
    }
    for item in checks {
      let labeled = { ..item, label: item.label + suffix, }
      outcomes.push(prove_check(one, until, labeled, step~, precision~))
    }
  }
  let mut pass = 0
  let mut fail = 0
  let mut ok = true
  for o in outcomes {
    match o {
      Pass(_) => pass += 1
      Fail(severity~, ..) => {
        fail += 1
        if severity is Error {
          ok = false
        }
      }
    }
  }
  { ok, pass, fail, outcomes, }
}
