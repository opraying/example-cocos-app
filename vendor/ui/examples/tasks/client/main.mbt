///|
extern "js" fn register_tasks_hooks(get_fetches : () -> Int32) -> Unit =
  #| (getFetches) => { globalThis.__tasksFetches = getFetches; globalThis.__tasksBooted = true; }

///|
extern "js" fn record_tasks_error(msg : String) -> Unit =
  #| (msg) => { globalThis.__tasksErrors = globalThis.__tasksErrors || []; globalThis.__tasksErrors.push(msg); }

///|
fn main {
  let app = @app.TasksApp::new(@app.seeded_store())
  let doc = @Window.document() catch {
    err => {
      record_tasks_error("document failed: \{err}")
      return
    }
  }
  ignore(
    @UiDom.hydrate_or_mount_by_id(
      doc,
      "app",
      app.component(),
      app.route_of(@UiDom.current_browser_url()),
    ) catch {
      err => {
        record_tasks_error("hydrate failed: \{err}")
        return
      }
    },
  )
  register_tasks_hooks(() => app.store.fetches())
}
