///|
/// Demand-driven reactive SQLite table versioning and lazy query watches built
/// on `@reactive.Graph` + `@reactive.LazyMemo`.
///
/// Key properties:
/// - Hidden/unmounted pages watching a table perform ZERO SQLite re-queries on
///   table writes until demanded.
/// - Multiple table mutations inside one SQL statement or transaction flush in
///   a single `@reactive.Graph::batch`.
/// - Queries whose result set is `Eq`-equal to the previous snapshot short-circuit
///   downstream UI effects automatically.

///|
/// Maps normalized SQL table names to monotonic `@reactive.Signal[Int64]`
/// version counters on a `@reactive.Graph`.
pub struct ReactiveTableSignals {
  priv graph : @reactive.Graph
  priv owner : @reactive.Owner
  priv tables : Map[String, @reactive.Signal[Int64]]
  priv all_version : @reactive.Signal[Int64]
}

///|
/// Creates a `ReactiveTableSignals` owned by a dedicated root (automatically
/// disposed when the enclosing owner on `graph` disposes).
pub fn ReactiveTableSignals::new(
  graph : @reactive.Graph,
) -> ReactiveTableSignals {
  let (owner, all_version) = graph.root(() => graph.signal(0L))
  let rts : ReactiveTableSignals = {
    graph,
    owner,
    tables: Map([]),
    all_version,
  }
  if graph.has_owner() {
    graph.on_cleanup(() => rts.dispose())
  }
  rts
}

///|
/// Returns (or lazily allocates) the version signal for `table`.
pub fn ReactiveTableSignals::table_signal(
  self : ReactiveTableSignals,
  table : String,
) -> @reactive.Signal[Int64] {
  let norm = strip_sql_ident(table)
  match self.tables.get(norm) {
    Some(sig) => sig
    None => {
      let sig = self.graph.run_with_owner(self.owner, () => {
        self.graph.signal(0L)
      })
      self.tables[norm] = sig
      sig
    }
  }
}

///|
/// Bumps version signals for all `mutated_tables` (plus `all_version`) in a
/// single reactive batch. Returns the number of mutated tables processed.
pub fn ReactiveTableSignals::invalidate_tables(
  self : ReactiveTableSignals,
  mutated_tables : Array[String],
) -> Int32 {
  if mutated_tables.length() == 0 {
    return 0
  }
  let mut count = 0
  self.graph.batch(() => {
    ignore(self.all_version.update(v => v + 1L))
    for t in mutated_tables {
      let norm = strip_sql_ident(t)
      if norm != "" {
        count += 1
        match self.tables.get(norm) {
          Some(sig) => ignore(sig.update(v => v + 1L))
          None => ()
        }
      }
    }
  })
  count
}

///|
/// Extracts mutated table names from `sql` and invalidates their signals.
pub fn ReactiveTableSignals::invalidate_sql(
  self : ReactiveTableSignals,
  sql : String,
) -> Int32 {
  self.invalidate_tables(extract_mutated_tables(sql))
}

///|
/// Invalidates every tracked table signal in a single batch.
pub fn ReactiveTableSignals::invalidate_all(
  self : ReactiveTableSignals,
) -> Int32 {
  let mut count = 0
  self.graph.batch(() => {
    ignore(self.all_version.update(v => v + 1L))
    for _, sig in self.tables {
      ignore(sig.update(v => v + 1L))
      count += 1
    }
  })
  count
}

///|
/// Creates a demand-driven `@reactive.LazyMemo[T]` query that depends on
/// `tables` (or all tables when `tables` is empty).
/// Unobserved queries do ZERO database work when tables mutate; observed
/// queries re-run on demand and suppress downstream UI updates when `Eq` matches.
pub fn[T : Eq] ReactiveTableSignals::watch_lazy(
  self : ReactiveTableSignals,
  tables : Array[String],
  run : () -> T raise,
) -> @reactive.LazyMemo[T] {
  let deps : Array[@reactive.Signal[Int64]] = []
  if tables.length() == 0 {
    deps.push(self.all_version)
  } else {
    for t in tables {
      let norm = strip_sql_ident(t)
      if norm != "" {
        deps.push(self.table_signal(norm))
      }
    }
    if deps.length() == 0 {
      deps.push(self.all_version)
    }
  }
  self.graph.try_lazy_memo(() => {
    for d in deps {
      ignore(d.get())
    }
    run()
  })
}

///|
/// Disposes all table version signals owned by this tracker.
pub fn ReactiveTableSignals::dispose(self : ReactiveTableSignals) -> Unit {
  self.tables.clear()
  self.owner.dispose()
}

///|
/// Executes `sql` on `ReactiveDbConn` and immediately invalidates matching
/// reactive table signals in a single batch.
pub fn ReactiveDbConn::exec_reactive(
  self : ReactiveDbConn,
  signals : ReactiveTableSignals,
  sql : String,
) -> Unit raise DbError {
  self.exec(sql)
  ignore(signals.invalidate_sql(sql))
}
