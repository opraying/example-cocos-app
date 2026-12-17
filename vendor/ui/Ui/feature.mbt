/// - **Overlay**: higher-order — Swappable `Feature[Props, Ev]` service keys backed by `SlotKey`/`Dyn` and `Layer` (`native + js`).

///|
/// Type-erased feature mount callback registered into `RuntimeContext` via `LayerEntry::FeatureHandler`.
pub struct FeatureMounter {
  priv mount : (Dyn, (Dyn) -> Unit, RuntimeContext, String, String) -> ChildInstance
}

///|
/// Construct a `FeatureMounter` wrapping a type-erased child mounting function.
/// The two trailing `String`s are the reconciling parent's `instance_path`
/// and the effective key (see `ChildMount::mount_fn`); the mounter builds
/// the feature instance path from them.
pub fn FeatureMounter::make(
  mount : (Dyn, (Dyn) -> Unit, RuntimeContext, String, String) -> ChildInstance,
) -> FeatureMounter {
  { mount, }
}

///|
/// Swappable UI feature service contract separating `(Props, Ev)` from concrete component implementation.
/// Apps provide the production implementation via `Feature::to_layer` / `Feature::to_emit_layer`,
/// while tests provide a fake via the same `Layer` API.
pub struct Feature[Props, Ev] {
  priv id : Int32
  priv name : String
  priv props_slot : SlotKey[Props]
  priv ev_slot : SlotKey[Ev]
}

///|
/// Declare a typed `Feature[Props, Ev]` service key with a stable path segment `name`.
pub fn[Props, Ev] Feature::make(name : String) -> Feature[Props, Ev] {
  { id: alloc_id(), name, props_slot: SlotKey::new(), ev_slot: SlotKey::new(), }
}

///|
/// Return the unique numeric identifier of this `Feature`.
pub fn[Props, Ev] Feature::id(self : Feature[Props, Ev]) -> Int32 {
  self.id
}

///|
/// Return the stable path segment name of this `Feature`.
pub fn[Props, Ev] Feature::name(self : Feature[Props, Ev]) -> String {
  self.name
}

///|
/// Provide a `UiComp` implementation for a non-emitting `Feature[Props, Unit]` as a `Layer[R]`.
pub fn[Props, Model, Msg, R] Feature::to_layer(
  self : Feature[Props, Unit],
  comp : UiComp[Props, Model, Msg, NoEnv],
) -> Layer[R] {
  let feat_props_slot = self.props_slot
  let comp_props_slot = comp.props_slot
  let mounter = FeatureMounter::make(fn(
    feat_props_dyn,
    _emit_up,
    rt,
    parent_path,
    effective_key,
  ) {
    let path = parent_path + "/feature/" + self.name + "[" + effective_key + "]"
    let init_props = match feat_props_slot.unpack(feat_props_dyn) {
      Some(p) => p
      None => abort("Feature::to_layer props type mismatch for " + self.name)
    }
    let inner = mount_comp_instance(
      comp,
      comp_props_slot.pack(init_props),
      None,
      rt,
      path,
    )
    {
      // Propagate the inner instance's opt-in: reconciliation remounts
      // this wrapper only when the implementation comp opted in.
      remount_on_props_mismatch: inner.remount_on_props_mismatch,
      // Probe propagates to the inner instance (through the feature
      // props slot), so reconciliation never installs a refreshed emit
      // handler on a wrapper whose inner instance rejects the props (B4).
      accepts_props: fn(next_feat_props_dyn) {
        match feat_props_slot.unpack(next_feat_props_dyn) {
          Some(next_p) => (inner.accepts_props)(comp_props_slot.pack(next_p))
          None => false
        }
      },
      update_emit_fn: fn(next_emit_up) { (inner.update_emit_fn)(next_emit_up) },
      update_props: fn(next_feat_props_dyn) {
        match feat_props_slot.unpack(next_feat_props_dyn) {
          Some(next_p) => (inner.update_props)(comp_props_slot.pack(next_p))
          None => false
        }
      },
      render_fn: inner.render_fn,
      park_fn: inner.park_fn,
      unpark_fn: inner.unpark_fn,
      dispose_fn: inner.dispose_fn,
      sync_queries_fn: inner.sync_queries_fn,
      sync_subs_fn: inner.sync_subs_fn,
      export_models_fn: inner.export_models_fn,
      restore_models_fn: inner.restore_models_fn,
      collect_head_fn: inner.collect_head_fn,
    }
  })
  Layer::single(FeatureHandler(self.id, mounter))
}

///|
/// Provide an event-emitting `UiEmitComp` implementation for `Feature[Props, Ev]` as a `Layer[R]`.
pub fn[Props, Model, Msg, Ev, R] Feature::to_emit_layer(
  self : Feature[Props, Ev],
  comp : UiEmitComp[Props, Model, Msg, Ev, NoEnv],
) -> Layer[R] {
  let feat_props_slot = self.props_slot
  let feat_ev_slot = self.ev_slot
  let comp_props_slot = comp.props_slot
  let comp_ev_slot = comp.ev_slot
  let mounter = FeatureMounter::make(fn(
    feat_props_dyn,
    emit_up,
    rt,
    parent_path,
    effective_key,
  ) {
    let path = parent_path + "/feature/" + self.name + "[" + effective_key + "]"
    let init_props = match feat_props_slot.unpack(feat_props_dyn) {
      Some(p) => p
      None =>
        abort("Feature::to_emit_layer props type mismatch for " + self.name)
    }
    let bridged_emit = fn(comp_ev_dyn : Dyn) {
      match comp_ev_slot.unpack(comp_ev_dyn) {
        Some(ev) => emit_up(feat_ev_slot.pack(ev))
        None => ()
      }
    }
    let inner = mount_emit_instance(
      comp,
      comp_props_slot.pack(init_props),
      bridged_emit,
      rt,
      path,
    )
    {
      // Propagate the inner instance's opt-in: reconciliation remounts
      // this wrapper only when the implementation comp opted in.
      remount_on_props_mismatch: inner.remount_on_props_mismatch,
      // Probe propagates to the inner instance (through the feature
      // props slot), so reconciliation never installs a refreshed emit
      // handler on a wrapper whose inner instance rejects the props (B4).
      accepts_props: fn(next_feat_props_dyn) {
        match feat_props_slot.unpack(next_feat_props_dyn) {
          Some(next_p) => (inner.accepts_props)(comp_props_slot.pack(next_p))
          None => false
        }
      },
      // Re-bridge the inner emit handler onto the latest outer emit-up so
      // reconciliation updates reach this feature's implementation.
      update_emit_fn: fn(next_emit_up) {
        (inner.update_emit_fn)(fn(comp_ev_dyn) {
          match comp_ev_slot.unpack(comp_ev_dyn) {
            Some(ev) => next_emit_up(feat_ev_slot.pack(ev))
            None => ()
          }
        })
      },
      update_props: fn(next_feat_props_dyn) {
        match feat_props_slot.unpack(next_feat_props_dyn) {
          Some(next_p) => (inner.update_props)(comp_props_slot.pack(next_p))
          None => false
        }
      },
      render_fn: inner.render_fn,
      park_fn: inner.park_fn,
      unpark_fn: inner.unpark_fn,
      dispose_fn: inner.dispose_fn,
      sync_queries_fn: inner.sync_queries_fn,
      sync_subs_fn: inner.sync_subs_fn,
      export_models_fn: inner.export_models_fn,
      restore_models_fn: inner.restore_models_fn,
      collect_head_fn: inner.collect_head_fn,
    }
  })
  Layer::single(FeatureHandler(self.id, mounter))
}

///|
fn make_fallback_instance(
  render_fallback : () -> RenderedNode,
) -> ChildInstance {
  {
    // Fallback instances never remount on props mismatch.
    remount_on_props_mismatch: false,
    // No props type to reject: accepts everything, so reconciliation
    // takes the Refresh path (emit update is a no-op below) and the
    // always-`true` `update_props` keeps it from remount-looping.
    accepts_props: fn(_) { true },
    update_emit_fn: fn(_) { () },
    // No props type to mismatch: always "applied" so reconciliation
    // never remount-loops on the fallback.
    update_props: fn(_) { true },
    render_fn: render_fallback,
    park_fn: () => (),
    unpark_fn: () => (),
    dispose_fn: () => (),
    sync_queries_fn: () => (),
    sync_subs_fn: () => (),
    export_models_fn: fn(_) { () },
    restore_models_fn: fn(_) { () },
    collect_head_fn: fn() { { path: "", entries: [], children: [], } },
  }
}

///|
/// Render a swappable non-emitting `Feature[FProps, Unit]` inside a parent view.
/// When no implementation is provided in the `RuntimeContext`, renders `fallback` (or `ViewNode::empty()`).
/// A fallback instance mounted this way is never remounted on props mismatch:
/// a provider that appears later does not swap the fallback instance out
/// (pre-existing behavior — the mount is fixed at first reconciliation).
pub fn[Props, Msg, FProps, R] ViewCtx::feature(
  self : ViewCtx[Props],
  feat : Feature[FProps, Unit],
  props : FProps,
  key~ : String = "",
  fallback? : () -> ViewNode[Msg, R],
) -> ViewNode[Msg, R] {
  ignore(self)
  let feat_id = feat.id
  let feat_name = "feature/" + feat.name
  let mount_fn = fn(
    p_dyn : Dyn,
    emit_up : (Dyn) -> Unit,
    rt : RuntimeContext,
    parent_path : String,
    effective_key : String,
  ) -> ChildInstance {
    match rt.current_services.get_feature(feat_id) {
      Some(mounter) => {
        let inner = (mounter.mount)(
          p_dyn, emit_up, rt, parent_path, effective_key,
        )
        let fpath = parent_path +
          "/feature/" +
          feat.name +
          "[" +
          effective_key +
          "]"
        if !rt.is_server_flag && rt.hydrated_deferred.contains(fpath) {
          rt.hydrated_deferred.remove(fpath)
          {
            ..inner,
            render_fn: () => {
              let rendered = (inner.render_fn)()
              RFragment([
                make_comment_marker_node("$d:" + fpath),
                rendered,
                make_comment_marker_node("/$d:" + fpath),
              ])
            },
          }
        } else {
          inner
        }
      }
      None => {
        let fpath = parent_path +
          "/feature/" +
          feat.name +
          "[" +
          effective_key +
          "]"
        make_fallback_instance(() => {
          let fb_rendered = match fallback {
            Some(fb) => render_static_vnode(fb().raw)
            None => REmpty
          }
          if rt.is_server_flag {
            rt.record_deferred_path(fpath)
            RFragment([
              make_comment_marker_node("$d:" + fpath),
              fb_rendered,
              make_comment_marker_node("/$d:" + fpath),
            ])
          } else {
            fb_rendered
          }
        })
      }
    }
  }
  {
    raw: Child({
      comp_name: feat_name,
      key,
      props_dyn: feat.props_slot.pack(props),
      mount_fn,
      // The implementation comp is unknown at construction, so the spec
      // side never opts in; the retained instance's own flag governs.
      remount_on_props_mismatch: false,
      on_emit: fn(_) { None },
    }),
    phantom: None,
  }
}

///|
/// Render a swappable event-emitting `Feature[FProps, FEv]` inside a parent view, mapping `FEv -> Msg?`.
/// When no implementation is provided in the `RuntimeContext`, renders `fallback` (or `ViewNode::empty()`).
/// A fallback instance mounted this way is never remounted on props mismatch:
/// a provider that appears later does not swap the fallback instance out
/// (pre-existing behavior — the mount is fixed at first reconciliation).
pub fn[Props, Msg, FProps, FEv, R] ViewCtx::feature_on(
  self : ViewCtx[Props],
  feat : Feature[FProps, FEv],
  props : FProps,
  on_emit~ : (FEv) -> Msg?,
  key~ : String = "",
  fallback? : () -> ViewNode[Msg, R],
) -> ViewNode[Msg, R] {
  ignore(self)
  let feat_id = feat.id
  let feat_name = "feature/" + feat.name
  let ev_slot = feat.ev_slot
  let mount_fn = fn(
    p_dyn : Dyn,
    emit_up : (Dyn) -> Unit,
    rt : RuntimeContext,
    parent_path : String,
    effective_key : String,
  ) -> ChildInstance {
    match rt.current_services.get_feature(feat_id) {
      Some(mounter) => {
        let inner = (mounter.mount)(
          p_dyn, emit_up, rt, parent_path, effective_key,
        )
        let fpath = parent_path +
          "/feature/" +
          feat.name +
          "[" +
          effective_key +
          "]"
        if !rt.is_server_flag && rt.hydrated_deferred.contains(fpath) {
          rt.hydrated_deferred.remove(fpath)
          {
            ..inner,
            render_fn: () => {
              let rendered = (inner.render_fn)()
              RFragment([
                make_comment_marker_node("$d:" + fpath),
                rendered,
                make_comment_marker_node("/$d:" + fpath),
              ])
            },
          }
        } else {
          inner
        }
      }
      None => {
        let fpath = parent_path +
          "/feature/" +
          feat.name +
          "[" +
          effective_key +
          "]"
        make_fallback_instance(() => {
          let fb_rendered = match fallback {
            Some(fb) => render_static_vnode(fb().raw)
            None => REmpty
          }
          if rt.is_server_flag {
            rt.record_deferred_path(fpath)
            RFragment([
              make_comment_marker_node("$d:" + fpath),
              fb_rendered,
              make_comment_marker_node("/$d:" + fpath),
            ])
          } else {
            fb_rendered
          }
        })
      }
    }
  }
  {
    raw: Child({
      comp_name: feat_name,
      key,
      props_dyn: feat.props_slot.pack(props),
      mount_fn,
      // The implementation comp is unknown at construction, so the spec
      // side never opts in; the retained instance's own flag governs.
      remount_on_props_mismatch: false,
      on_emit: fn(d) {
        match ev_slot.unpack(d) {
          Some(ev) => on_emit(ev)
          None => None
        }
      },
    }),
    phantom: None,
  }
}

///|
fn[Msg] render_static_vnode(node : VNode[Msg]) -> RenderedNode {
  match node {
    Empty => REmpty
    Text(s) => RText(s)
    DynText(g) => RDynText(g)
    Fragment(xs) => RFragment(xs.map(render_static_vnode))
    Element(tag~, key~, ref_name~, attrs~, dyn_attrs~, props~, children~, ..) =>
      RElement(
        tag~,
        key~,
        ref_name~,
        attrs~,
        dyn_attrs~,
        props~,
        events=[],
        children=children.map(render_static_vnode),
      )
    Child(_) => REmpty
    BoundPlace(fallback~, ..) =>
      match fallback {
        Some(fb) => render_static_vnode(fb)
        None => REmpty
      }
    ClientOnly(fallback~, ..) => render_static_vnode(fallback)
  }
}
