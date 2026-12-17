///|
pub enum TaskApi {}

///|
pub(all) enum Msg {
  Navigate(Route)
  DraftChanged(String)
  DraftBlurred
  Submit
  Created(Task)
  ToggleDone(Int32, Bool)
  StatusSaved(Task)
  AskDelete(Int32)
  ConfirmOpen(Bool)
  ConfirmDelete
  Deleted(Int32)
  Failed(ApiError)
  Pushed(Int32)
  DismissFlash
}

///|
#derive(Eq, Debug, ToJson, @json.FromJson)
pub struct Model {
  route : Route
  draft : String
  form : @Ui.FormState
  confirm : Int32?
  flash : String?
  pushes : Int32
  pending : Int32
}

///|
pub struct TasksApp {
  store : TaskStore
  routes : @Ui.TypedRoutes[Route]
  tasks_q : @Ui.BoundQuery[Unit, Array[Task], ApiError]
  task_q : @Ui.BoundQuery[Int32, Task, ApiError]
  tasks_slot : @Ui.QuerySlot[Route, Model, Array[Task], ApiError]
  task_slot : @Ui.QuerySlot[Route, Model, Task, ApiError]
  create_svc : @Ui.CmdService[String, Task, ApiError, @Ui.Provided[TaskApi]]
  status_svc : @Ui.CmdService[
    (Int32, Status),
    Task,
    ApiError,
    @Ui.Provided[TaskApi],
  ]
  delete_svc : @Ui.CmdService[Int32, Int32, ApiError, @Ui.Provided[TaskApi]]
  validator : @Ui.FormValidator
}

///|
pub fn TasksApp::new(store : TaskStore) -> TasksApp {
  let tasks_q : @Ui.BoundQuery[Unit, Array[Task], ApiError] = @Ui.BoundQuery::make_sync(
    "tasks/list",
    fn(_) { store.list() },
    value_codec=@Ui.Codec::json(),
  )
  let task_q : @Ui.BoundQuery[Int32, Task, ApiError] = @Ui.BoundQuery::make_sync(
    "tasks/detail",
    id => store.get(id),
    value_codec=@Ui.Codec::json(),
  )
  {
    store,
    routes: task_routes(),
    tasks_q,
    task_q,
    tasks_slot: tasks_q.slot("tasks", fn(_, _) { Some(()) }),
    task_slot: task_q.slot("task", fn(_, m : Model) {
      match m.route {
        Detail(id) => Some(id)
        List(_) => None
      }
    }),
    create_svc: @Ui.CmdService::make("tasks/create", invalidates=fn(_) {
      [tasks_q.target()]
    }),
    status_svc: @Ui.CmdService::make("tasks/status", invalidates=fn(args) {
      [tasks_q.target(), task_q.entry(args.0)]
    }),
    delete_svc: @Ui.CmdService::make("tasks/delete", invalidates=fn(id) {
      [tasks_q.target(), task_q.entry(id)]
    }),
    validator: @Ui.FormValidator::make_strings(
      [
        @Ui.form_field("title", required="Give the task a title", rules=[
          @Ui.FormRule::min_length(3, message="Use at least 3 characters"),
          @Ui.FormRule::max_length(80, message="Keep it under 80 characters"),
        ]),
      ],
      mode=@Ui.ValidationMode::OnBlur,
    ),
  }
}

///|
pub fn TasksApp::update(
  self : TasksApp,
  ctx : @Ui.UpdateCtx[Route, Model, Msg, @Ui.Provided[TaskApi]],
  msg : Msg,
) -> @Ui.UpdateStep[Model, Msg, @Ui.Provided[TaskApi]] {
  let m = ctx.model()
  let fail = fn(e : ApiError) { Failed(e) }
  match msg {
    Navigate(route) => ctx.set({ ..m, route, })
    DraftChanged(text) =>
      ctx.set({
        ..m,
        draft: text,
        form: self.validator.change(m.form, "title", text),
      })
    DraftBlurred =>
      ctx.set({ ..m, form: self.validator.blur(m.form, "title"), })
    Submit => {
      let (form, ok) = self.validator.submit(m.form)
      if !ok {
        ctx.set({ ..m, form, })
      } else {
        ctx
        .set({ ..m, form, pending: m.pending + 1, flash: None, })
        .run_one(
          self.create_svc.issue_match(
            m.draft,
            on_success=fn(t) { Created(t) },
            on_failure=fail,
          ),
        )
      }
    }
    Created(task) =>
      ctx.set({
        ..m,
        draft: "",
        form: self.validator.init(),
        pending: m.pending - 1,
        flash: Some("Added \"\{task.title}\""),
      })
    ToggleDone(id, done) =>
      ctx
      .set({ ..m, pending: m.pending + 1, })
      .run_one(
        self.status_svc.issue_match(
          (id, if done { Done } else { Todo }),
          on_success=fn(t) { StatusSaved(t) },
          on_failure=fail,
        ),
      )
    StatusSaved(_) => ctx.set({ ..m, pending: m.pending - 1, })
    AskDelete(id) => ctx.set({ ..m, confirm: Some(id), })
    ConfirmOpen(open) =>
      if open {
        ctx.set(m)
      } else {
        ctx.set({ ..m, confirm: None, })
      }
    ConfirmDelete =>
      match m.confirm {
        Some(id) =>
          ctx
          .set({ ..m, confirm: None, pending: m.pending + 1, })
          .run_one(
            self.delete_svc.issue_match(
              id,
              on_success=fn(i) { Deleted(i) },
              on_failure=fail,
            ),
          )
        None => ctx.set(m)
      }
    Deleted(id) => {
      let route = match m.route {
        Detail(cur) if cur == id => List(All)
        r => r
      }
      ctx.set({
        ..m,
        route,
        pending: m.pending - 1,
        flash: Some("Deleted task #\{id}"),
      })
    }
    Failed(err) =>
      ctx.set({
        ..m,
        pending: if m.pending > 0 {
          m.pending - 1
        } else {
          0
        },
        flash: Some(err.message()),
      })
    Pushed(n) => ctx.set({ ..m, pushes: n, })
    DismissFlash => ctx.set({ ..m, flash: None, })
  }
}

///|
pub(all) enum RowMsg {
  Check(Bool)
  Open
  Remove
}

///|
pub(all) enum RowEvent {
  Toggled(Int32, Bool)
  OpenRequested(Int32)
  RemoveRequested(Int32)
}

///|
fn task_row(
  routes : @Ui.TypedRoutes[Route],
) -> @Ui.UiEmitComp[Task, Unit, RowMsg, RowEvent, @Ui.NoEnv] {
  @UiHtml.emit_component(
    "TaskRow",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, msg) {
      let task = ctx.props()
      match msg {
        Check(done) => ctx.emit(Toggled(task.id, done))
        Open => ctx.emit(OpenRequested(task.id))
        Remove => ctx.emit(RemoveRequested(task.id))
      }
    },
    view=fn(h, _) {
      let task = h.props()
      let done = task.status == Done
      @UiHtml.li(h)
      .attr("data-testid", "task-\{task.id}")
      .class_name(if done { "task done" } else { "task" })
      .children([
        @UiHtml.button(h)
        .attr("type", "button")
        .attr("role", "checkbox")
        .attr("aria-checked", if done { "true" } else { "false" })
        .attr("aria-label", "Mark \{task.title} done")
        .on_click(Check(!done))
        .children([@UiHtml.span(h).text_child(if done { "[x]" } else { "[ ]" })]),
        @UiHtml.a(h)
        .attr("href", routes.print(Detail(task.id)))
        .attr("data-testid", "open-\{task.id}")
        .on_ex(
          "click",
          fn(_) { Some(Open) },
          prevent_default=@Ui.PreventDefault::Always,
        )
        .text_child(task.title),
        @UiHtml.button(h)
        .attr("type", "button")
        .attr("data-testid", "delete-\{task.id}")
        .on_click(Remove)
        .text_child("Delete"),
      ])
    },
  )
}

///|
fn TasksApp::link(
  self : TasksApp,
  h : @Ui.ViewCtx[Route],
  route : Route,
  label : String,
  test_id : String,
) -> @Ui.ViewNode[Msg, @Ui.Provided[TaskApi]] {
  @UiHtml.a(h)
  .attr("href", self.routes.print(route))
  .attr("data-testid", test_id)
  .on_ex(
    "click",
    fn(_) { Some(Navigate(route)) },
    prevent_default=@Ui.PreventDefault::Always,
  )
  .text_child(label)
}

///|
fn TasksApp::list_view(
  self : TasksApp,
  h : @Ui.ViewCtx[Route],
  filter : Filter,
  row : @Ui.UiEmitComp[Task, Unit, RowMsg, RowEvent, @Ui.NoEnv],
) -> @Ui.ViewNode[Msg, @Ui.Provided[TaskApi]] {
  let result = self.tasks_slot.read(h)
  let on_row = fn(ev) {
    match ev {
      Toggled(id, done) => Some(ToggleDone(id, done))
      OpenRequested(id) => Some(Navigate(Detail(id)))
      RemoveRequested(id) => Some(AskDelete(id))
    }
  }
  let tab_specs = [("all", "All"), ("active", "Active"), ("done", "Done")]
  let tabs = @UiHtml.div(h).children([
    @UiHtml.div(h)
    .attr("role", "tablist")
    .children(
      tab_specs.map(fn(spec) {
        let (k, label) = spec
        @UiHtml.button(h)
        .attr("type", "button")
        .attr("role", "tab")
        .attr("aria-selected", if filter.key() == k { "true" } else { "false" })
        .on_click(Navigate(List(Filter::from_key(k))))
        .text_child(label)
      }),
    ),
  ])
  let body = match result.view() {
    @Ui.Initial | @Ui.Loading(previous=None) =>
      @UiHtml.p(h).attr("aria-busy", "true").text_child("Loading tasks...")
    @Ui.Failure(_, previous~) =>
      match previous {
        Some(_) =>
          @UiHtml.p(h).attr("role", "alert").text_child("Refresh failed")
        None =>
          @UiHtml.p(h).attr("role", "alert").text_child("Could not load tasks")
      }
    @Ui.Success(tasks) | @Ui.Loading(previous=Some(tasks)) => {
      let shown = tasks.filter(fn(t) { filter.matches(t) })
      if shown.is_empty() {
        @UiHtml.p(h).attr("data-testid", "empty").text_child("Nothing here")
      } else {
        @UiHtml.ul(h)
        .attr("data-testid", "task-list")
        .children(
          shown.map(fn(t) {
            h.child_on(row, t, on_emit=on_row, key=t.id.to_string()).relax()
          }),
        )
      }
    }
  }
  let remaining = match result.value() {
    Some(tasks) => tasks.filter(fn(t) { t.status == Todo }).length()
    None => 0
  }
  @UiHtml.section(h).children([
    tabs,
    body,
    @UiHtml.p(h)
    .attr("data-testid", "remaining")
    .text_child("\{remaining} left"),
  ])
}

///|
fn TasksApp::detail_view(
  self : TasksApp,
  h : @Ui.ViewCtx[Route],
) -> @Ui.ViewNode[Msg, @Ui.Provided[TaskApi]] {
  let result = self.task_slot.read(h)
  let content = match result.view() {
    @Ui.Initial | @Ui.Loading(previous=None) =>
      @UiHtml.p(h).text_child("Loading task...")
    @Ui.Success(task) | @Ui.Loading(previous=Some(task)) =>
      @UiHtml.div(h)
      .attr("data-testid", "detail")
      .children([
        @UiHtml.h2(h).text_child(task.title),
        @UiHtml.p(h).text_child(
          match task.status {
            Todo => "Status: to do"
            Done => "Status: done"
          },
        ),
      ])
    @Ui.Failure(e, ..) =>
      @UiHtml.p(h).attr("role", "alert").text_child(e.message())
  }
  @UiHtml.section(h).children([
    self.link(h, List(All), "Back to all tasks", "back"),
    content,
  ])
}

///|
fn TasksApp::form_view(
  self : TasksApp,
  h : @Ui.ViewCtx[Route],
  m : Model,
) -> @Ui.ViewNode[Msg, @Ui.Provided[TaskApi]] {
  let report = self.validator.validate(m.form)
  let error = match report.field_view("title") {
    @Ui.Invalid(_, errs) if errs.length() > 0 =>
      @UiHtml.p(h)
      .attr("role", "alert")
      .attr("data-testid", "title-error")
      .text_child(errs[0])
    _ => @Ui.ViewNode::empty()
  }
  @UiHtml.form(h)
  .attr("data-testid", "new-task")
  .attr("novalidate", "")
  .on_submit(Submit)
  .children([
    @UiHtml.input(h)
    .attr("name", "title")
    .attr("placeholder", "What needs doing?")
    .attr("data-testid", "title")
    .prop_str("value", m.draft)
    .on_input(fn(s) { DraftChanged(s) })
    .on_ex("blur", fn(_) { Some(DraftBlurred) })
    .to_node(),
    @UiHtml.button(h)
    .attr("type", "submit")
    .bool_attr("disabled", m.pending > 0)
    .text_child("Add task"),
    error,
  ])
}

///|
fn confirm_view(
  h : @Ui.ViewCtx[Route],
  m : Model,
) -> @Ui.ViewNode[Msg, @Ui.Provided[TaskApi]] {
  if m.confirm is Some(_) {
    @UiHtml.div(h).children([
      @UiHtml.div(h)
      .attr("role", "dialog")
      .attr("aria-modal", "true")
      .attr("popover", "manual")
      .attr("data-state", "open")
      .class_name("confirm-popup")
      .attr("data-testid", "confirm")
      .children([
        @UiHtml.h2(h).text_child("Delete this task?"),
        @UiHtml.p(h).text_child("This cannot be undone."),
        @UiHtml.button(h)
        .attr("type", "button")
        .attr("data-testid", "confirm-delete")
        .on_click(ConfirmDelete)
        .text_child("Delete"),
        @UiHtml.button(h)
        .attr("type", "button")
        .attr("data-testid", "cancel")
        .on_click(ConfirmOpen(false))
        .text_child("Cancel"),
      ]),
    ])
  } else {
    @Ui.ViewNode::empty()
  }
}

///|
pub fn TasksApp::component(
  self : TasksApp,
) -> @Ui.UiComp[Route, Model, Msg, @Ui.NoEnv] {
  let row = task_row(self.routes)
  let store = self.store
  let root : @Ui.UiComp[Route, Model, Msg, @Ui.Provided[TaskApi]] = @UiHtml.component(
    "TasksApp",
    model_codec=@Ui.Codec::json(),
    init=fn(ctx) {
      ctx.set({
        route: ctx.props(),
        draft: "",
        form: self.validator.init(),
        confirm: None,
        flash: None,
        pushes: 0,
        pending: 0,
      })
    },
    update=fn(ctx, msg) { self.update(ctx, msg) },
    queries=[self.tasks_slot.decl(), self.task_slot.decl()],
    subscriptions=fn(_, _) {
      [
        @Ui.SubItem::from_pubsub("tasks/pushes", store.changes(), fn(n) {
          Pushed(n)
        }),
      ]
    },
    view=fn(h, m) {
      let flash = match m.flash {
        Some(text) =>
          @UiHtml.div(h)
          .attr("role", "status")
          .attr("data-testid", "flash")
          .children([
            @UiHtml.span(h).text_child(text),
            @UiHtml.button(h)
            .attr("type", "button")
            .on_click(DismissFlash)
            .text_child("Dismiss"),
          ])
        None => @Ui.ViewNode::empty()
      }
      let page = match m.route {
        List(filter) => self.list_view(h, filter, row)
        Detail(_) => self.detail_view(h)
      }
      @UiHtml.main_el(h)
      .class_name("tasks-app")
      .children([
        @UiHtml.header(h).children([
          @UiHtml.h1(h).text_child("Tasks"),
          @UiHtml.span(h)
          .attr("data-testid", "pushes")
          .text_child("\{m.pushes} updates"),
        ]),
        flash,
        page,
        self.form_view(h, m),
        confirm_view(h, m),
      ])
    },
  )
  let services : @Ui.Layer[@Ui.Provided[TaskApi]] = self.create_svc
    .to_layer_sync(title => store.create(title))
    .merge(
      self.status_svc.to_layer_sync(args => store.set_status(args.0, args.1)),
    )
    .merge(self.delete_svc.to_layer_sync(id => store.delete(id)))
  root.provide(services).provide_query(self.tasks_q).provide_query(self.task_q)
}

///|
pub fn TasksApp::route_of(self : TasksApp, url : String) -> Route {
  self.routes.parse(url).unwrap_or(List(All))
}

///|
pub fn TasksApp::href(self : TasksApp, route : Route) -> String {
  self.routes.print(route)
}
