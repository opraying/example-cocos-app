///|
/// Structured error envelope `{"ok":false,"error":"<code>"}`.
pub fn ecosystem_error_json(code : String) -> String {
  Json::object({ "ok": Json::boolean(false), "error": Json::string(code) }).stringify()
}

///|
/// Service name -> `(op, payload_json) -> result_json` handler map. Handlers
/// registered here take priority over the injected fallback dispatcher.
pub struct EcosystemCapRegistry {
  priv services : Map[String, (String, String) -> String]
}

///|
pub fn EcosystemCapRegistry::new() -> EcosystemCapRegistry {
  { services: Map([]), }
}

///|
/// Register (or replace) the handler for `service`.
pub fn EcosystemCapRegistry::register(
  self : EcosystemCapRegistry,
  service : String,
  handler : (String, String) -> String,
) -> Unit {
  self.services.set(service, handler)
}

///|
/// Remove the handler for `service`; returns whether one was registered.
pub fn EcosystemCapRegistry::unregister(
  self : EcosystemCapRegistry,
  service : String,
) -> Bool {
  match self.services.get(service) {
    Some(_) => {
      self.services.remove(service)
      true
    }
    None => false
  }
}

///|
pub fn EcosystemCapRegistry::has_service(
  self : EcosystemCapRegistry,
  service : String,
) -> Bool {
  self.services.contains(service)
}

///|
/// Sorted names of all registered services.
pub fn EcosystemCapRegistry::service_names(
  self : EcosystemCapRegistry,
) -> Array[String] {
  let out : Array[String] = []
  for name, _ in self.services {
    out.push(name)
  }
  out.sort()
  out
}

///|
/// Route `(service, op, payload_json)` to the registered handler. Unknown
/// services answer `{"ok":false,"error":"unknown_service"}`.
pub fn EcosystemCapRegistry::dispatch(
  self : EcosystemCapRegistry,
  service : String,
  op : String,
  payload_json : String,
) -> String {
  match self.services.get(service) {
    Some(handler) => handler(op, payload_json)
    None => ecosystem_error_json("unknown_service")
  }
}

///|
/// Dispatch through `registry` first, then the injected `fallback` router,
/// then the `unknown_service` envelope.
pub fn ecosystem_route(
  registry : EcosystemCapRegistry,
  fallback : ((String, String, String) -> String)?,
  service : String,
  op : String,
  payload_json : String,
) -> String {
  if service == "" {
    return ecosystem_error_json("unknown_service")
  }
  if registry.has_service(service) {
    return registry.dispatch(service, op, payload_json)
  }
  match fallback {
    Some(f) => f(service, op, payload_json)
    None => ecosystem_error_json("unknown_service")
  }
}

///|
/// Per-session `ecosystem` capability host backing `dispatch` and `services`.
pub struct EcosystemCapHost {
  registry : EcosystemCapRegistry
  priv fallback : ((String, String, String) -> String)?
  priv fallback_names : Array[String]
}

///|
pub fn EcosystemCapHost::new(
  registry~ : EcosystemCapRegistry = EcosystemCapRegistry::new(),
  fallback~ : ((String, String, String) -> String)? = None,
  fallback_names~ : Array[String] = [],
) -> EcosystemCapHost {
  { registry, fallback, fallback_names, }
}

///|
pub fn EcosystemCapHost::dispatch(
  self : EcosystemCapHost,
  service : String,
  op : String,
  payload_json : String,
) -> String {
  ecosystem_route(self.registry, self.fallback, service, op, payload_json)
}

///|
pub fn EcosystemCapHost::services_json(self : EcosystemCapHost) -> String {
  let seen : Map[String, Bool] = Map([])
  if self.fallback is Some(_) {
    for name in self.fallback_names {
      seen[name] = true
    }
  }
  for name in self.registry.service_names() {
    seen[name] = true
  }
  let out : Array[String] = []
  for name, _ in seen {
    out.push(name)
  }
  out.sort()
  Json::array(out.map(fn(s) { Json::string(s) })).stringify()
}

///|
/// Capability contract of `ecosystem` (unified JSON capability dispatcher).
pub fn ecosystem_cap_table() -> @CapTable.CapTable[EcosystemCapHost] {
  @CapTable.CapTable::new(
    "ecosystem",
    doc="Unified ecosystem capability dispatcher and service registry.",
    [
      @CapTable.OpSpec::new(
        "dispatch",
        args=[("service", Str), ("op", Str), ("payloadJson", Str)],
        ret=Str,
        fn(h, args) {
          Ok(
            Str(
              h.dispatch(
                @HostValue.arg_str(args, 0),
                @HostValue.arg_str(args, 1),
                @HostValue.arg_str(args, 2),
              ),
            ),
          )
        },
      ),
      @CapTable.OpSpec::new("services", ret=Str, fn(h, _args) {
        Ok(Str(h.services_json()))
      }),
    ],
  )
}

///|
/// Package the `ecosystem` capability for `CapSession::mount` or Hermes `extension_of`.
pub fn ecosystem_cap_mount(
  registry~ : EcosystemCapRegistry = EcosystemCapRegistry::new(),
  fallback~ : ((String, String, String) -> String)? = None,
  fallback_names~ : Array[String] = [],
  on_materialize~ : () -> Unit = fn() { () },
) -> @CapMount.CapMount[EcosystemCapHost] {
  @CapMount.CapMount::new(
    ecosystem_cap_table(),
    make_host=fn() {
      on_materialize()
      EcosystemCapHost::new(registry~, fallback~, fallback_names~)
    },
    on_reload=Keep,
  )
}
