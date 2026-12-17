///|
let next_design_hub_sub_id : Ref[Int32] = Ref(1)

///|
fn alloc_design_hub_sub_id() -> Int32 {
  let id = next_design_hub_sub_id.val
  next_design_hub_sub_id.val = id + 1
  id
}

///|
/// Reactive active/scoped `DesignSystemSpec` theme hub decoupled from `UiHostCore`.
pub struct DesignHub {
  priv mut active_design : @TailwindTokens.DesignSystemSpec
  priv design_system_subs : Map[
    Int32,
    (@TailwindTokens.DesignSystemSpec) -> Unit,
  ]
  priv scoped_designs : Map[String, (@TailwindTokens.DesignSystemSpec, Bool?)]
  priv scoped_design_subs : Map[
    Int32,
    (String, @TailwindTokens.DesignSystemSpec, Bool?) -> Unit,
  ]
}

///|
pub fn DesignHub::new(design? : @TailwindTokens.DesignSystemSpec) -> DesignHub {
  {
    active_design: design.unwrap_or(@TailwindTokens.default_design_system()),
    design_system_subs: Map([]),
    scoped_designs: Map([]),
    scoped_design_subs: Map([]),
  }
}

///|
/// Read the active `@TailwindTokens.DesignSystemSpec`.
pub fn DesignHub::active_design_system(
  self : DesignHub,
) -> @TailwindTokens.DesignSystemSpec {
  self.active_design
}

///|
/// Switch the active `@TailwindTokens.DesignSystemSpec` and notify all listeners.
pub fn DesignHub::set_design_system(
  self : DesignHub,
  design : @TailwindTokens.DesignSystemSpec,
) -> Unit {
  self.active_design = design
  let snap : Array[(@TailwindTokens.DesignSystemSpec) -> Unit] = []
  for _, cb in self.design_system_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(design)
  }
}

///|
/// Read a named subtree theme override (`@TailwindTokens.DesignSystemSpec` and optional forced dark mode).
pub fn DesignHub::scoped_design_system(
  self : DesignHub,
  scope : String,
) -> (@TailwindTokens.DesignSystemSpec, Bool?)? {
  self.scoped_designs.get(scope)
}

///|
/// Snapshot all registered subtree theme overrides as `(scope, design, dark_opt)`.
pub fn DesignHub::scoped_designs_snapshot(
  self : DesignHub,
) -> Array[(String, @TailwindTokens.DesignSystemSpec, Bool?)] {
  let out : Array[(String, @TailwindTokens.DesignSystemSpec, Bool?)] = []
  self.scoped_designs.each(fn(scope, entry) {
    out.push((scope, entry.0, entry.1))
  })
  out
}

///|
/// Register or update a named subtree `@TailwindTokens.DesignSystemSpec` override and notify listeners.
pub fn DesignHub::set_scoped_design_system(
  self : DesignHub,
  scope : String,
  design : @TailwindTokens.DesignSystemSpec,
  dark? : Bool,
) -> Unit {
  self.scoped_designs[scope] = (design, dark)
  let snap : Array[(String, @TailwindTokens.DesignSystemSpec, Bool?) -> Unit] = []
  for _, cb in self.scoped_design_subs {
    snap.push(cb)
  }
  for cb in snap {
    cb(scope, design, dark)
  }
}

///|
/// Subscribe to `@TailwindTokens.DesignSystemSpec` changes. Returns an unsubscribe closure.
pub fn DesignHub::on_design_system(
  self : DesignHub,
  cb : (@TailwindTokens.DesignSystemSpec) -> Unit,
) -> () -> Unit {
  let id = alloc_design_hub_sub_id()
  self.design_system_subs[id] = cb
  () => self.design_system_subs.remove(id)
}

///|
/// Subscribe to named subtree `@TailwindTokens.DesignSystemSpec` changes. Returns an unsubscribe closure.
pub fn DesignHub::on_scoped_design(
  self : DesignHub,
  cb : (String, @TailwindTokens.DesignSystemSpec, Bool?) -> Unit,
) -> () -> Unit {
  let id = alloc_design_hub_sub_id()
  self.scoped_design_subs[id] = cb
  () => self.scoped_design_subs.remove(id)
}
