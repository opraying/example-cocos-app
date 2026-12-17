///|
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) enum Status {
  Todo
  Done
}

///|
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) struct Task {
  id : Int32
  title : String
  status : Status
}

///|
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) enum Filter {
  All
  Active
  Completed
}

///|
pub fn Filter::key(self : Filter) -> String {
  match self {
    All => "all"
    Active => "active"
    Completed => "done"
  }
}

///|
pub fn Filter::from_key(k : String) -> Filter {
  match k {
    "active" => Active
    "done" => Completed
    _ => All
  }
}

///|
pub fn Filter::matches(self : Filter, task : Task) -> Bool {
  match self {
    All => true
    Active => task.status == Todo
    Completed => task.status == Done
  }
}

///|
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) enum Route {
  List(Filter)
  Detail(Int32)
}

///|
#derive(Eq, Debug)
pub(all) suberror ApiError {
  NotFound(Int32)
  Duplicate(String)
}

///|
pub fn ApiError::message(self : ApiError) -> String {
  match self {
    NotFound(id) => "Task #\{id} no longer exists"
    Duplicate(title) => "A task named \"\{title}\" already exists"
  }
}
