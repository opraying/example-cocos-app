///|
fn main {
  let app = @app.TasksApp::new(@app.seeded_store())
  let ssr = @UiHtml.render_to_html_sync(app.component(), app.route_of("/"))
  let has_milk = ssr.html().contains("Buy milk")
  let has_tablist = ssr.html().contains("role=\"tablist\"")
  println(
    "tasks ssr ok: fetches=\{app.store.fetches()} has_buy_milk=\{has_milk} has_tablist=\{has_tablist}",
  )
}
