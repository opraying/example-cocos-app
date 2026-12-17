///|
/// Build a Native-vocabulary Elm-Architecture component (`UiComp`), symmetric with `@UiHtml.component`.
pub fn[Props, Model, Msg, R] component(
  name : String,
  init~ : (@Ui.InitCtx[Props, Model, Msg, R]) -> @Ui.UpdateStep[Model, Msg, R],
  update~ : (@Ui.UpdateCtx[Props, Model, Msg, R], Msg) -> @Ui.UpdateStep[
    Model,
    Msg,
    R,
  ],
  view~ : (@Ui.ViewCtx[Props], Model) -> @Ui.ViewNode[Msg, R],
  subscriptions? : (Model, Props) -> Array[@Ui.SubItem[Msg, R]],
  queries? : ArrayView[@Ui.CompQuery[Props, Model]],
  shares? : ArrayView[@Ui.SharedBinding[Model, Msg]],
  props_eq? : (Props, Props) -> Bool,
  model_codec? : @Ui.Codec[Model],
) -> @Ui.UiComp[Props, Model, Msg, R] {
  @Ui.UiComp::make(
    name,
    init~,
    update~,
    view~,
    subscriptions?,
    queries?,
    shares?,
    props_eq?,
    model_codec?,
  )
}

///|
/// Build an event-emitting Native component (`UiEmitComp`), symmetric with `@UiHtml.emit_component`.
pub fn[Props, Model, Msg, Ev, R] emit_component(
  name : String,
  init~ : (@Ui.EmitInitCtx[Props, Model, Msg, Ev, R]) -> @Ui.EmitStep[
    Model,
    Msg,
    Ev,
    R,
  ],
  update~ : (@Ui.EmitUpdateCtx[Props, Model, Msg, Ev, R], Msg) -> @Ui.EmitStep[
    Model,
    Msg,
    Ev,
    R,
  ],
  view~ : (@Ui.ViewCtx[Props], Model) -> @Ui.ViewNode[Msg, R],
  subscriptions? : (Model, Props) -> Array[@Ui.SubItem[Msg, R]],
  queries? : ArrayView[@Ui.CompQuery[Props, Model]],
  shares? : ArrayView[@Ui.SharedBinding[Model, Msg]],
  props_eq? : (Props, Props) -> Bool,
  model_codec? : @Ui.Codec[Model],
) -> @Ui.UiEmitComp[Props, Model, Msg, Ev, R] {
  @Ui.UiEmitComp::make(
    name,
    init~,
    update~,
    view~,
    subscriptions?,
    queries?,
    shares?,
    props_eq?,
    model_codec?,
  )
}
