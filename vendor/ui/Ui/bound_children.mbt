/// - **Overlay**: higher-order — Strongly-typed Bound Children (`#11276`) with 1:1 API symmetry to `opraying/effect-ui@0.9.0` (`native + js`).

///|
priv struct BoundChildSpec[Msg] {
  slot_name : String
  item_key : String?
  instance_key : String
  props_dyn : Dyn
  // Trailing args: reconciling parent path + bound segment (`~slot[key]`);
  // the closure builds `parent_path + "/" + segment` as the instance path.
  mount_fn : (Dyn, (Dyn) -> Unit, RuntimeContext, String, String) -> ChildInstance
  // Opt-in carried from the bound comp at `bind_child*` construction
  // (see `ChildMount::remount_on_props_mismatch`): reconciliation
  // remounts on props-probe rejection when either this flag or the
  // retained instance's own flag is set; otherwise neither props nor
  // emit are touched on rejection (B4).
  remount_on_props_mismatch : Bool
  on_emit : (Dyn) -> Msg?
}

///|
/// A declarative bound-child entry passed to `UiComp::make(children=[...])` (`#11276`).
/// Bound children start with their parent, keep their `Model`, queries, subscriptions, and
/// running commands while unplaced (with their reactive `Owner` parked offscreen), and
/// propagate their requirements `R` into the parent even when unplaced.
pub struct CompChild[Props, Model, Msg, R] {
  priv name : String
  priv eval : (Model, Props) -> Array[BoundChildSpec[Msg]]
  priv phantom : R?
}

///|
/// Widen a requirement-free bound child entry (`NoEnv`) into a parent component requiring `R`.
pub fn[Props, Model, Msg, R] CompChild::relax(
  self : CompChild[Props, Model, Msg, NoEnv],
) -> CompChild[Props, Model, Msg, R] {
  let _ = self.phantom
  { name: self.name, eval: self.eval, phantom: None, }
}

///|
/// A typed handle to a single (always-bound or optional) bound child declared via
/// `UiComp::{bind_child, bind_child_opt}` or `UiEmitComp::{bind_child, bind_child_opt}`.
/// Pass `.decl()` to the parent's `children=[...]` and call `.place(h, ...)` inside `view`.
pub struct BoundChildSlot[Props, Model, Msg, R] {
  priv entry : CompChild[Props, Model, Msg, R]
}

///|
/// Return the binding slot name of this `BoundChildSlot`.
pub fn[Props, Model, Msg, R] BoundChildSlot::name(
  self : BoundChildSlot[Props, Model, Msg, R],
) -> String {
  self.entry.name
}

///|
/// Convert this `BoundChildSlot` into a `CompChild` entry for `children=[...]`.
pub fn[Props, Model, Msg, R] BoundChildSlot::decl(
  self : BoundChildSlot[Props, Model, Msg, R],
) -> CompChild[Props, Model, Msg, R] {
  self.entry
}

///|
/// Widen a requirement-free `BoundChildSlot` (`NoEnv`) for use inside a parent requiring `R`.
pub fn[Props, Model, Msg, R] BoundChildSlot::relax(
  self : BoundChildSlot[Props, Model, Msg, NoEnv],
) -> BoundChildSlot[Props, Model, Msg, R] {
  { entry: self.entry.relax(), }
}

///|
/// Place this bound child in the parent's `view`.
/// Renders `fallback()` (or `ViewNode::empty()`) when an optional binding (`bind_child_opt`) is currently unbound.
pub fn[Props, Model, Msg, R] BoundChildSlot::place(
  self : BoundChildSlot[Props, Model, Msg, R],
  h : ViewCtx[Props],
  fallback? : () -> ViewNode[Msg, R],
) -> ViewNode[Msg, R] {
  ignore(h)
  let fb = match fallback {
    Some(f) => Some(f().raw)
    None => None
  }
  {
    raw: BoundPlace(slot_name=self.entry.name, item_key=None, fallback=fb),
    phantom: None,
  }
}

///|
/// A typed handle to a keyed collection of bound children declared via
/// `UiComp::bind_child_many` or `UiEmitComp::bind_child_many`.
/// Pass `.decl()` to the parent's `children=[...]` and call `.place(h, key, ...)` inside `view`.
pub struct BoundChildManySlot[Props, Model, Msg, R] {
  priv entry : CompChild[Props, Model, Msg, R]
}

///|
/// Return the binding slot name of this `BoundChildManySlot`.
pub fn[Props, Model, Msg, R] BoundChildManySlot::name(
  self : BoundChildManySlot[Props, Model, Msg, R],
) -> String {
  self.entry.name
}

///|
/// Convert this `BoundChildManySlot` into a `CompChild` entry for `children=[...]`.
pub fn[Props, Model, Msg, R] BoundChildManySlot::decl(
  self : BoundChildManySlot[Props, Model, Msg, R],
) -> CompChild[Props, Model, Msg, R] {
  self.entry
}

///|
/// Widen a requirement-free `BoundChildManySlot` (`NoEnv`) for use inside a parent requiring `R`.
pub fn[Props, Model, Msg, R] BoundChildManySlot::relax(
  self : BoundChildManySlot[Props, Model, Msg, NoEnv],
) -> BoundChildManySlot[Props, Model, Msg, R] {
  { entry: self.entry.relax(), }
}

///|
/// Place the bound child at `key` in the parent's `view`.
/// Renders `fallback()` (or `ViewNode::empty()`) when `key` is not currently bound in `keys`.
pub fn[Props, Model, Msg, R] BoundChildManySlot::place(
  self : BoundChildManySlot[Props, Model, Msg, R],
  h : ViewCtx[Props],
  key : String,
  fallback? : () -> ViewNode[Msg, R],
) -> ViewNode[Msg, R] {
  ignore(h)
  let fb = match fallback {
    Some(f) => Some(f().raw)
    None => None
  }
  {
    raw: BoundPlace(slot_name=self.entry.name, item_key=Some(key), fallback=fb),
    phantom: None,
  }
}

///|
/// Bind a single `UiComp` child to a parent component (`effect/ui/Component.child`).
/// The child lives while the parent lives (changing `key` restarts it) and keeps its state while unplaced.
pub fn[CProps, CModel, CMsg, R, PProps, PModel, PMsg] UiComp::bind_child(
  self : UiComp[CProps, CModel, CMsg, R],
  name : String,
  props~ : (PModel, PProps) -> CProps,
  key? : (PModel, PProps) -> String,
) -> BoundChildSlot[PProps, PModel, PMsg, R] {
  let comp = self
  let mount_fn = fn(
    p_dyn : Dyn,
    _emit_up : (Dyn) -> Unit,
    rt : RuntimeContext,
    parent_path : String,
    segment : String,
  ) -> ChildInstance {
    mount_comp_instance(comp, p_dyn, None, rt, parent_path + "/" + segment)
  }
  {
    entry: {
      name,
      eval: fn(
        model : PModel,
        p_props : PProps,
      ) -> Array[BoundChildSpec[PMsg]] {
        let c_props = props(model, p_props)
        let inst_key = match key {
          Some(kf) => kf(model, p_props)
          None => ""
        }
        [
          {
            slot_name: name,
            item_key: None,
            instance_key: inst_key,
            props_dyn: comp.props_slot.pack(c_props),
            mount_fn,
            remount_on_props_mismatch: comp.remount_on_props_mismatch,
            on_emit: fn(_) { None },
          },
        ]
      },
      phantom: None,
    },
  }
}

///|
/// Bind an optional `UiComp` child to a parent component (`effect/ui/Component.child`).
/// Returning `None` from `props` unbinds and disposes the child; returning `Some(p)` binds or updates it.
pub fn[CProps, CModel, CMsg, R, PProps, PModel, PMsg] UiComp::bind_child_opt(
  self : UiComp[CProps, CModel, CMsg, R],
  name : String,
  props~ : (PModel, PProps) -> CProps?,
  key? : (PModel, PProps) -> String,
) -> BoundChildSlot[PProps, PModel, PMsg, R] {
  let comp = self
  let mount_fn = fn(
    p_dyn : Dyn,
    _emit_up : (Dyn) -> Unit,
    rt : RuntimeContext,
    parent_path : String,
    segment : String,
  ) -> ChildInstance {
    mount_comp_instance(comp, p_dyn, None, rt, parent_path + "/" + segment)
  }
  {
    entry: {
      name,
      eval: fn(
        model : PModel,
        p_props : PProps,
      ) -> Array[BoundChildSpec[PMsg]] {
        match props(model, p_props) {
          None => []
          Some(c_props) => {
            let inst_key = match key {
              Some(kf) => kf(model, p_props)
              None => ""
            }
            [
              {
                slot_name: name,
                item_key: None,
                instance_key: inst_key,
                props_dyn: comp.props_slot.pack(c_props),
                mount_fn,
                remount_on_props_mismatch: comp.remount_on_props_mismatch,
                on_emit: fn(_) { None },
              },
            ]
          }
        }
      },
      phantom: None,
    },
  }
}

///|
/// Bind a keyed collection of `UiComp` children to a parent component (`effect/ui/Component.childMany`).
/// Each key in `keys(model, props)` keeps its own child instance while present; leaving `keys` ends it.
pub fn[CProps, CModel, CMsg, R, PProps, PModel, PMsg] UiComp::bind_child_many(
  self : UiComp[CProps, CModel, CMsg, R],
  name : String,
  keys~ : (PModel, PProps) -> Array[String],
  props~ : (PModel, PProps, String) -> CProps,
) -> BoundChildManySlot[PProps, PModel, PMsg, R] {
  let comp = self
  let mount_fn = fn(
    p_dyn : Dyn,
    _emit_up : (Dyn) -> Unit,
    rt : RuntimeContext,
    parent_path : String,
    segment : String,
  ) -> ChildInstance {
    mount_comp_instance(comp, p_dyn, None, rt, parent_path + "/" + segment)
  }
  {
    entry: {
      name,
      eval: fn(
        model : PModel,
        p_props : PProps,
      ) -> Array[BoundChildSpec[PMsg]] {
        let ks = keys(model, p_props)
        let out : Array[BoundChildSpec[PMsg]] = Array(capacity=ks.length())
        for k in ks {
          let c_props = props(model, p_props, k)
          out.push({
            slot_name: name,
            item_key: Some(k),
            instance_key: k,
            props_dyn: comp.props_slot.pack(c_props),
            mount_fn,
            remount_on_props_mismatch: comp.remount_on_props_mismatch,
            on_emit: fn(_) { None },
          })
        }
        out
      },
      phantom: None,
    },
  }
}

///|
/// Bind a single event-emitting `UiEmitComp` child to a parent component (`effect/ui/Component.child`).
/// Emitted events are mapped through `on_emit` into parent messages even while unplaced.
pub fn[CProps, CModel, CMsg, Ev, R, PProps, PModel, PMsg] UiEmitComp::bind_child(
  self : UiEmitComp[CProps, CModel, CMsg, Ev, R],
  name : String,
  props~ : (PModel, PProps) -> CProps,
  on_emit~ : (Ev) -> PMsg?,
  key? : (PModel, PProps) -> String,
) -> BoundChildSlot[PProps, PModel, PMsg, R] {
  let comp = self
  let ev_slot = comp.ev_slot
  let mount_fn = fn(
    p_dyn : Dyn,
    emit_up : (Dyn) -> Unit,
    rt : RuntimeContext,
    parent_path : String,
    segment : String,
  ) -> ChildInstance {
    mount_emit_instance(comp, p_dyn, emit_up, rt, parent_path + "/" + segment)
  }
  let map_emit = fn(d : Dyn) -> PMsg? {
    match ev_slot.unpack(d) {
      Some(ev) => on_emit(ev)
      None => None
    }
  }
  {
    entry: {
      name,
      eval: fn(
        model : PModel,
        p_props : PProps,
      ) -> Array[BoundChildSpec[PMsg]] {
        let c_props = props(model, p_props)
        let inst_key = match key {
          Some(kf) => kf(model, p_props)
          None => ""
        }
        [
          {
            slot_name: name,
            item_key: None,
            instance_key: inst_key,
            props_dyn: comp.props_slot.pack(c_props),
            mount_fn,
            remount_on_props_mismatch: comp.remount_on_props_mismatch,
            on_emit: map_emit,
          },
        ]
      },
      phantom: None,
    },
  }
}

///|
/// Bind an optional event-emitting `UiEmitComp` child to a parent component (`effect/ui/Component.child`).
/// Returning `None` from `props` unbinds and disposes the child; returning `Some(p)` binds or updates it.
pub fn[CProps, CModel, CMsg, Ev, R, PProps, PModel, PMsg] UiEmitComp::bind_child_opt(
  self : UiEmitComp[CProps, CModel, CMsg, Ev, R],
  name : String,
  props~ : (PModel, PProps) -> CProps?,
  on_emit~ : (Ev) -> PMsg?,
  key? : (PModel, PProps) -> String,
) -> BoundChildSlot[PProps, PModel, PMsg, R] {
  let comp = self
  let ev_slot = comp.ev_slot
  let mount_fn = fn(
    p_dyn : Dyn,
    emit_up : (Dyn) -> Unit,
    rt : RuntimeContext,
    parent_path : String,
    segment : String,
  ) -> ChildInstance {
    mount_emit_instance(comp, p_dyn, emit_up, rt, parent_path + "/" + segment)
  }
  let map_emit = fn(d : Dyn) -> PMsg? {
    match ev_slot.unpack(d) {
      Some(ev) => on_emit(ev)
      None => None
    }
  }
  {
    entry: {
      name,
      eval: fn(
        model : PModel,
        p_props : PProps,
      ) -> Array[BoundChildSpec[PMsg]] {
        match props(model, p_props) {
          None => []
          Some(c_props) => {
            let inst_key = match key {
              Some(kf) => kf(model, p_props)
              None => ""
            }
            [
              {
                slot_name: name,
                item_key: None,
                instance_key: inst_key,
                props_dyn: comp.props_slot.pack(c_props),
                mount_fn,
                remount_on_props_mismatch: comp.remount_on_props_mismatch,
                on_emit: map_emit,
              },
            ]
          }
        }
      },
      phantom: None,
    },
  }
}

///|
/// Bind a keyed collection of event-emitting `UiEmitComp` children (`effect/ui/Component.childMany`).
/// `on_emit(ev, key)` receives each child's event and key even while that child is unplaced.
pub fn[CProps, CModel, CMsg, Ev, R, PProps, PModel, PMsg] UiEmitComp::bind_child_many(
  self : UiEmitComp[CProps, CModel, CMsg, Ev, R],
  name : String,
  keys~ : (PModel, PProps) -> Array[String],
  props~ : (PModel, PProps, String) -> CProps,
  on_emit~ : (Ev, String) -> PMsg?,
) -> BoundChildManySlot[PProps, PModel, PMsg, R] {
  let comp = self
  let ev_slot = comp.ev_slot
  let mount_fn = fn(
    p_dyn : Dyn,
    emit_up : (Dyn) -> Unit,
    rt : RuntimeContext,
    parent_path : String,
    segment : String,
  ) -> ChildInstance {
    mount_emit_instance(comp, p_dyn, emit_up, rt, parent_path + "/" + segment)
  }
  {
    entry: {
      name,
      eval: fn(
        model : PModel,
        p_props : PProps,
      ) -> Array[BoundChildSpec[PMsg]] {
        let ks = keys(model, p_props)
        let out : Array[BoundChildSpec[PMsg]] = Array(capacity=ks.length())
        for k in ks {
          let c_props = props(model, p_props, k)
          out.push({
            slot_name: name,
            item_key: Some(k),
            instance_key: k,
            props_dyn: comp.props_slot.pack(c_props),
            mount_fn,
            remount_on_props_mismatch: comp.remount_on_props_mismatch,
            on_emit: fn(d : Dyn) -> PMsg? {
              match ev_slot.unpack(d) {
                Some(ev) => on_emit(ev, k)
                None => None
              }
            },
          })
        }
        out
      },
      phantom: None,
    },
  }
}
