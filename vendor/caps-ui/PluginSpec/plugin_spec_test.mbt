///|
test "FeaturePlugin and NapiAddonDecl work with zero ui-host / ui-native imports" {
  let cap_def = @CapMount.CapMount::new(
    @CapTable.CapTable::new("acme.sensor", []),
    make_host=fn() { () },
  ).def()
  let addon = @PluginSpec.NapiAddonDecl::new(
    name="acme_sensor_rt",
    static_symbol="napi_register_acme_sensor",
  )
  let plugin : @PluginSpec.FeaturePlugin[Int32] = @PluginSpec.FeaturePlugin::new(
    name="acme-sensor",
    version="0.2.0",
    caps=[cap_def],
    views=[
      @PluginSpec.stateless_view("acme:gauge", fn() {
        @UiHostCore.HostCustomViewSpec::make(create=fn() { 1 })
      }),
    ],
    kit_defs=[
      fn(reg) {
        let spec : @UiKitSpec.ComponentSpec = {
          name: "acme::Gauge",
          js_name: "acme:Gauge",
          meta: @UiKitSpec.ComponentMeta::new(role="img"),
          layer: Core,
          slots: [],
          props: [],
          events: [],
          actions: [],
        }
        reg.add(
          @UiKitAuthoring.define_bag_component(spec, fn(_) {
            @Ui.ViewBuilder::make("ui:label").to_node()
          }),
        )
      },
    ],
    system_components=["Switch"],
  ).with_napi_addon(addon)

  assert_eq(plugin.name, "acme-sensor")
  assert_eq(plugin.version, "0.2.0")
  assert_eq(plugin.caps.length(), 1)
  assert_eq(plugin.views.length(), 1)
  assert_eq(plugin.kit_defs.length(), 1)
  assert_eq(plugin.system_components, ["Switch"])
  assert_eq(plugin.get_extensions(@PluginSpec.napi_addon_ext), [addon])
}
