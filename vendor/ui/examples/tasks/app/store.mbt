///|
pub struct TaskStore {
  priv tasks : Array[Task]
  priv mut next_id : Int32
  priv mut version : Int32
  priv changes : @Ui.PubSub[Int32]
  priv mut fetches : Int32
}

///|
pub fn TaskStore::new(seed : ArrayView[String]) -> TaskStore {
  let store : TaskStore = {
    tasks: [],
    next_id: 1,
    version: 0,
    changes: @Ui.PubSub::unbounded(),
    fetches: 0,
  }
  for title in seed {
    ignore(store.insert(title))
  }
  store
}

///|
pub fn seeded_store() -> TaskStore {
  TaskStore::new(["Buy milk", "Ship release", "Call Ada"])
}

///|
fn TaskStore::insert(self : TaskStore, title : String) -> Task {
  let task : Task = { id: self.next_id, title, status: Todo, }
  self.next_id += 1
  self.tasks.push(task)
  task
}

///|
fn TaskStore::bump(self : TaskStore) -> Unit {
  self.version += 1
  ignore(self.changes.publish(self.version))
}

///|
pub fn TaskStore::fetches(self : TaskStore) -> Int32 {
  self.fetches
}

///|
pub fn TaskStore::changes(self : TaskStore) -> @Ui.PubSub[Int32] {
  self.changes
}

///|
fn TaskStore::index_of(self : TaskStore, id : Int32) -> Int32? {
  for i, t in self.tasks {
    if t.id == id {
      return Some(i)
    }
  }
  None
}

///|
pub fn TaskStore::list(self : TaskStore) -> Array[Task] {
  self.fetches += 1
  self.tasks.copy()
}

///|
pub fn TaskStore::get(self : TaskStore, id : Int32) -> Task raise ApiError {
  self.fetches += 1
  match self.index_of(id) {
    Some(i) => self.tasks[i]
    None => raise NotFound(id)
  }
}

///|
pub fn TaskStore::create(
  self : TaskStore,
  title : String,
) -> Task raise ApiError {
  let clean = title.trim().to_owned()
  if self.tasks.iter().any(fn(t) { t.title.to_lower() == clean.to_lower() }) {
    raise Duplicate(clean)
  }
  let task = self.insert(clean)
  self.bump()
  task
}

///|
pub fn TaskStore::set_status(
  self : TaskStore,
  id : Int32,
  status : Status,
) -> Task raise ApiError {
  match self.index_of(id) {
    Some(i) => {
      let next : Task = { ..self.tasks[i], status, }
      self.tasks[i] = next
      self.bump()
      next
    }
    None => raise NotFound(id)
  }
}

///|
pub fn TaskStore::delete(self : TaskStore, id : Int32) -> Int32 raise ApiError {
  match self.index_of(id) {
    Some(i) => {
      ignore(self.tasks.remove(i))
      self.bump()
      id
    }
    None => raise NotFound(id)
  }
}
