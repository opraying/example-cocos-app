///|
fn parse_positive_int(raw : String) -> Int32? {
  if raw.is_empty() {
    return None
  }
  let mut acc = 0
  for ch in raw {
    let code = ch.to_int()
    if code < 48 || code > 57 {
      return None
    }
    acc = acc * 10 + (code - 48)
  }
  if acc > 0 {
    Some(acc)
  } else {
    None
  }
}

///|
pub fn task_routes() -> @Ui.TypedRoutes[Route] {
  @Ui.TypedRoutes::make(
    [
      ("All", @Ui.UiRoute::make("/")),
      ("Active", @Ui.UiRoute::make("/active")),
      ("Done", @Ui.UiRoute::make("/done")),
      ("Detail", @Ui.UiRoute::make("/tasks/:id", param_names=["id"])),
    ],
    decode=fn(m) {
      match m.tag() {
        "All" => Some(List(All))
        "Active" => Some(List(Active))
        "Done" => Some(List(Completed))
        "Detail" =>
          match m.param("id") {
            Some(s) =>
              match parse_positive_int(s) {
                Some(id) => Some(Detail(id))
                None => None
              }
            None => None
          }
        _ => None
      }
    },
    encode=fn(r) {
      match r {
        List(All) => @Ui.MatchedRoute::make("All")
        List(Active) => @Ui.MatchedRoute::make("Active")
        List(Completed) => @Ui.MatchedRoute::make("Done")
        Detail(id) =>
          @Ui.MatchedRoute::make("Detail", params=[("id", id.to_string())])
      }
    },
  )
}
