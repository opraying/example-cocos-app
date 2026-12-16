///|
/// Navigation stack reconciliation, modal show/dismiss, and per-frame transition stepping.

///|
fn[D : ToolkitDriver] NavAndOverlayController::apply_motion(
  self : NavAndOverlayController,
  motion : NavMotion,
  e : Double,
  driver : D,
) -> Unit {
  match motion {
    PushMotion(stack~, entering~, below~, fade~) => {
      let width = self.frame_of(stack).w
      let (tx, below_tx) = nav_push_offsets(width, e)
      if fade {
        self.commit_layout(
          driver,
          entering,
          self.frame_of(entering),
          Transform2D::identity(),
          e,
        )
      } else {
        self.commit_layout(
          driver,
          entering,
          self.frame_of(entering),
          Transform2D::translate(tx, 0.0),
          1.0,
        )
        match below {
          Some(b) =>
            self.commit_layout(
              driver,
              b,
              self.frame_of(b),
              Transform2D::translate(below_tx, 0.0),
              1.0,
            )
          None => ()
        }
      }
    }
    PopMotion(stack~, leaving~, below~, fade~) => {
      let width = self.frame_of(stack).w
      let (tx, below_tx) = nav_pop_offsets(width, e)
      match leaving {
        LeaveView(v) =>
          if fade {
            self.commit_layout(
              driver,
              v,
              self.frame_of(v),
              Transform2D::identity(),
              1.0 - e,
            )
          } else {
            self.commit_layout(
              driver,
              v,
              self.frame_of(v),
              Transform2D::translate(tx, 0.0),
              1.0,
            )
          }
        LeaveSnapshot(snap) =>
          if fade {
            driver.apply_nav_layer(
              PlaceSnapshot(snapshot_id=snap, tx=0.0, ty=0.0, opacity=1.0 - e),
            )
          } else {
            driver.apply_nav_layer(
              PlaceSnapshot(snapshot_id=snap, tx~, ty=0.0, opacity=1.0),
            )
          }
      }
      match below {
        Some(b) if !fade =>
          self.commit_layout(
            driver,
            b,
            self.frame_of(b),
            Transform2D::translate(below_tx, 0.0),
            1.0,
          )
        _ => ()
      }
    }
    ModalInMotion(id~, fade~) => {
      let (_, vh, _) = driver.viewport_metrics()
      let f = self.frame_of(id)
      let dist = (vh - f.y).max(f.h)
      if fade {
        self.commit_layout(driver, id, f, Transform2D::identity(), e)
      } else {
        self.commit_layout(
          driver,
          id,
          f,
          Transform2D::translate(0.0, dist * (1.0 - e)),
          1.0,
        )
      }
    }
    ModalOutMotion(snapshot_id~, fade~, distance~, ..) =>
      if fade {
        driver.apply_nav_layer(
          PlaceSnapshot(snapshot_id~, tx=0.0, ty=0.0, opacity=1.0 - e),
        )
      } else {
        driver.apply_nav_layer(
          PlaceSnapshot(snapshot_id~, tx=0.0, ty=distance * e, opacity=1.0),
        )
      }
  }
}

///|
fn[D : ToolkitDriver] NavAndOverlayController::end_motion(
  self : NavAndOverlayController,
  motion : NavMotion,
  driver : D,
) -> Unit {
  self.apply_motion(motion, 1.0, driver)
  match motion {
    PushMotion(stack~, below~, ..) => {
      match below {
        Some(b) => {
          driver.apply_nav_layer(SetScreenShown(id=b, shown=false))
          self.commit_layout(
            driver,
            b,
            self.frame_of(b),
            Transform2D::identity(),
            1.0,
          )
        }
        None => ()
      }
      let top = self.stacks.get(stack).bind(s => s.last()).unwrap_or(0)
      driver.apply_nav_layer(SettleStack(stack~, top_screen=top))
    }
    PopMotion(stack~, leaving~, ..) => {
      match leaving {
        LeaveView(v) => {
          driver.apply_nav_layer(SetScreenShown(id=v, shown=false))
          self.commit_layout(
            driver,
            v,
            self.frame_of(v),
            Transform2D::identity(),
            1.0,
          )
        }
        LeaveSnapshot(snap) =>
          driver.apply_nav_layer(DropSnapshot(snapshot_id=snap))
      }
      let top = self.stacks.get(stack).bind(s => s.last()).unwrap_or(0)
      driver.apply_nav_layer(SettleStack(stack~, top_screen=top))
    }
    ModalInMotion(id~, ..) => {
      self.commit_layout(
        driver,
        id,
        self.frame_of(id),
        Transform2D::identity(),
        1.0,
      )
      self.pending_events.push(NavShow(id~))
    }
    ModalOutMotion(id~, snapshot_id~, ..) => {
      driver.apply_nav_layer(DropSnapshot(snapshot_id~))
      self.pending_events.push(NavDismiss(id~))
    }
  }
}

///|
fn[D : ToolkitDriver] NavAndOverlayController::finish_matching(
  self : NavAndOverlayController,
  pred : (NavMotion) -> Bool,
  driver : D,
) -> Unit {
  let mut i = 0
  while i < self.transitions.length() {
    if pred(self.transitions[i].motion) {
      let tr = self.transitions.remove(i)
      self.end_motion(tr.motion, driver)
    } else {
      i += 1
    }
  }
}

///|
fn[D : ToolkitDriver] NavAndOverlayController::start_motion(
  self : NavAndOverlayController,
  duration_ms : Double,
  motion : NavMotion,
  driver : D,
) -> Unit {
  self.apply_motion(motion, 0.0, driver)
  self.transitions.push({ start_ms: @double.not_a_number, duration_ms, motion, })
}

///|
fn[D : ToolkitDriver] NavAndOverlayController::reconcile_stack(
  self : NavAndOverlayController,
  stack : Int32,
  driver : D,
) -> Unit {
  self.finish_matching(m => m.stack_id() == Some(stack), driver)
  let screens = self.stack_children.get(stack).unwrap_or([]).copy()
  let prev = self.stacks.get(stack).unwrap_or([]).copy()
  self.stacks.set(stack, screens)
  let snap_opt = self.pending_snapshots.get(stack)
  self.pending_snapshots.remove(stack)

  let old_top = prev.last()
  let new_top = screens.last()
  match new_top {
    Some(top) => driver.apply_nav_layer(SetScreenShown(id=top, shown=true))
    None => ()
  }
  driver.apply_nav_layer(SettleStack(stack~, top_screen=new_top.unwrap_or(0)))

  let drop_snap = fn() {
    match snap_opt {
      Some((_, h)) => driver.apply_nav_layer(DropSnapshot(snapshot_id=h))
      None => ()
    }
  }

  let (o, n) = match (old_top, new_top) {
    (Some(o), Some(n)) if o != n => (o, n)
    _ => {
      drop_snap()
      return
    }
  }
  let pushing = !prev.contains(n)
  self.last_stack_transition = if pushing { Push } else { Pop }
  let anim = if pushing {
    self.screen_animations.get(n).unwrap_or(Default)
  } else {
    self.screen_animations.get(o).unwrap_or(Default)
  }
  let width = self.frame_of(stack).w
  match screen_motion_params(anim, self.reduce_motion) {
    None => {
      self.last_stack_fade = false
      drop_snap()
      if screens.contains(o) {
        driver.apply_nav_layer(SetScreenShown(id=o, shown=false))
      }
    }
    Some((dur, fade)) if width > 0.0 => {
      self.last_stack_fade = fade
      if pushing {
        drop_snap()
        let below = if screens.contains(o) {
          driver.apply_nav_layer(SetScreenShown(id=o, shown=true))
          Some(o)
        } else {
          None
        }
        self.start_motion(
          dur,
          PushMotion(stack~, entering=n, below~, fade~),
          driver,
        )
      } else {
        let leaving = if screens.contains(o) {
          drop_snap()
          driver.apply_nav_layer(SetScreenShown(id=o, shown=true))
          LeaveView(o)
        } else {
          match snap_opt {
            Some((sid, h)) if sid == o => LeaveSnapshot(h)
            _ => {
              drop_snap()
              return
            }
          }
        }
        self.start_motion(
          dur,
          PopMotion(stack~, leaving~, below=Some(n), fade~),
          driver,
        )
      }
    }
    Some((_, fade)) => {
      self.last_stack_fade = fade
      drop_snap()
    }
  }
}

///|
fn[D : ToolkitDriver] NavAndOverlayController::show_modal(
  self : NavAndOverlayController,
  id : Int32,
  driver : D,
) -> Unit {
  let anim = self.modal_animations.get(id).unwrap_or(Slide)
  match modal_motion_params(anim, self.reduce_motion) {
    None => self.pending_events.push(NavShow(id~))
    Some((dur, fade)) =>
      self.start_motion(dur, ModalInMotion(id~, fade~), driver)
  }
}

///|
/// Dismiss modal `id`, capturing a transition snapshot when animation is enabled.
pub fn[D : ToolkitDriver] NavAndOverlayController::dismiss_modal(
  self : NavAndOverlayController,
  id : Int32,
  driver : D,
) -> Unit {
  self.presenting_modals.retain(m => m != id)
  self.finish_matching(m => m is ModalInMotion(id=mid, ..) && mid == id, driver)
  let anim = self.modal_animations.get(id).unwrap_or(Slide)
  match modal_motion_params(anim, self.reduce_motion) {
    Some((dur, fade)) => {
      let snap = self.next_snapshot_id
      self.next_snapshot_id += 1
      driver.apply_nav_layer(
        CaptureSnapshot(snapshot_id=snap, source_id=id, host_id=1),
      )
      let (_, vh, _) = driver.viewport_metrics()
      let f = self.frame_of(id)
      let distance = (vh - f.y).max(f.h)
      self.start_motion(
        dur,
        ModalOutMotion(id~, snapshot_id=snap, fade~, distance~),
        driver,
      )
    }
    None => self.pending_events.push(NavDismiss(id~))
  }
}

///|
/// Reconcile any stack/modal mutations queued in this mount batch.
pub fn[D : ToolkitDriver] NavAndOverlayController::nav_end_batch(
  self : NavAndOverlayController,
  driver : D,
) -> Unit {
  while self.dirty_stacks.length() > 0 {
    let stack = self.dirty_stacks.remove(0)
    self.reconcile_stack(stack, driver)
  }
  while self.presenting_modals.length() > 0 {
    let modal = self.presenting_modals.remove(0)
    self.show_modal(modal, driver)
  }
}

///|
/// Step active navigation transitions and deferred leave animations.
pub fn[D : ToolkitDriver] NavAndOverlayController::tick_nav(
  self : NavAndOverlayController,
  now_ms : Double,
  driver : D,
) -> Bool {
  self.nav_end_batch(driver)
  for tr in self.transitions {
    if tr.start_ms.is_nan() {
      tr.start_ms = now_ms
    }
  }
  let mut i = 0
  while i < self.transitions.length() {
    let tr = self.transitions[i]
    let start = if tr.start_ms.is_nan() { now_ms } else { tr.start_ms }
    let dur = if tr.duration_ms < 1.0 { 1.0 } else { tr.duration_ms }
    let p = (now_ms - start) / dur
    if p >= 1.0 {
      let ended = self.transitions.remove(i)
      self.end_motion(ended.motion, driver)
    } else {
      self.apply_motion(tr.motion, nav_ease(p), driver)
      i += 1
    }
  }

  if !self.leaving.is_empty() {
    let leave_ids : Array[Int32] = Array(capacity=self.leaving.length())
    for id, _ in self.leaving {
      leave_ids.push(id)
    }
    for id in leave_ids {
      guard self.leaving.get(id) is Some(lv) else { continue }
      let start = if lv.start_ms.is_nan() {
        lv.start_ms = now_ms
        now_ms
      } else {
        lv.start_ms
      }
      let p = (now_ms - start) / lv.duration_ms
      if p >= 1.0 {
        self.leaving.remove(id)
        self.node_parents.remove(id)
        if lv.destroy {
          self.node_kinds.remove(id)
          self.node_frames.remove(id)
        }
        driver.unmount_node(id, lv.destroy)
      } else {
        let e = nav_ease(p)
        let f = self.node_frames.get(id).unwrap_or(lv.frame)
        let tr = if lv.scale_out {
          let s = 1.0 - 0.15 * e
          Transform2D::scale(s, s)
        } else {
          Transform2D::identity()
        }
        self.commit_layout(driver, id, f, tr, 1.0 - e)
      }
    }
  }
  self.wants_frames()
}

///|
/// Return `true` when active transitions, deferred leaves, or pending tooltips need frames.
pub fn NavAndOverlayController::wants_frames(
  self : NavAndOverlayController,
) -> Bool {
  if !self.dirty_stacks.is_empty() ||
    !self.presenting_modals.is_empty() ||
    !self.transitions.is_empty() ||
    !self.leaving.is_empty() {
    return true
  }
  for o in self.overlays {
    if o.kind == Tooltip && o.hover_since_ms >= 0.0 && !o.open {
      return true
    }
  }
  false
}
