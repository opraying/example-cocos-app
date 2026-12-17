///|
fn main {
  let app = @app.TasksApp::new(@app.seeded_store())
  let ssr = @UiHtml.render_to_html_sync(app.component(), app.route_of("/"), head=[
    @Ui.head_title("Tasks — opraying/ui"),
  ])
  let html = "<!doctype html><html><head><meta charset=\"utf-8\">" +
    ssr.head_html() +
    "<style>dialog::backdrop{background:rgba(0,0,0,.35)}.confirm-popup{background:#fff;padding:16px;border-radius:8px}</style>" +
    "</head><body><div id=\"app\">" +
    ssr.html() +
    "</div>" +
    ssr.hydration_script_tag() +
    "<script>window.__tasksErrors=[];window.addEventListener('error',e=>window.__tasksErrors.push(String(e.message||e)));window.addEventListener('unhandledrejection',e=>window.__tasksErrors.push(String(e.reason||e)));window.__preHydrateMain=document.querySelector('main.tasks-app');</script>" +
    "<script type=\"module\" src=\"/tasks-client.js\"></script></body></html>"
  println(html)
}
