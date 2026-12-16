///|
/// `cn_merge` microbenchmarks (`moon bench`).

///|
/// Component-composition style inputs: a base recipe plus overrides.
let merge_bench_conflicting : Array[String] = [
  "px-2 py-1 px-4 bg-red-500 hover:bg-blue-500 bg-white rounded-tl-lg rounded-xl",
  "border-t-8 border-l-2 border-t-rose-500 border-red-500 gap-x-2 gap-y-4 gap-3",
  "p-2! p-4 size-10 w-4 text-sm text-center text-red-500 text-lg font-bold font-mono",
  "dark:md:p-2 dark:md:p-4 group-hover/card:bg-red-500 group-hover/card:bg-blue-500",
  "inline-flex items-center justify-center rounded-md text-sm font-medium h-10 px-4 py-2 bg-primary text-primary-foreground hover:bg-primary/90 h-9 px-3 rounded-lg",
  "flex flex-col gap-2 p-6 shadow-sm border rounded-xl bg-card text-card-foreground p-4 gap-4 shadow-md",
]

///|
/// Already-merged class strings (no conflicts): the common steady state.
let merge_bench_clean : Array[String] = [
  "flex items-center justify-between gap-x-4 px-4 py-2.5 text-sm font-medium", "w-64 h-12 min-w-0 max-w-md flex-1 shrink-0 overflow-hidden rounded-lg border",
  "hover:bg-blue-700 focus-visible:ring-2 dark:bg-slate-900 md:w-96 disabled:opacity-50",
  "grid grid-cols-2 col-span-2 row-start-1 translate-x-1/2 -rotate-6 scale-110",
]

///|
test "bench: cn_merge conflicting x6" (b : @bench.T) {
  b.bench(() => {
    for s in merge_bench_conflicting {
      b.keep(@TailwindMerge.cn_merge(s))
    }
  })
}

///|
test "bench: cn_merge non-conflicting x4" (b : @bench.T) {
  b.bench(() => {
    for s in merge_bench_clean {
      b.keep(@TailwindMerge.cn_merge(s))
    }
  })
}

///|
test "bench: cn_merge single class x8" (b : @bench.T) {
  let singles = [
    "p-4", "flex", "hover:bg-blue-500", "text-sm", "rounded-lg", "w-full", "md:grid",
    "bg-[#1e293b]",
  ]
  b.bench(() => {
    for s in singles {
      b.keep(@TailwindMerge.cn_merge(s))
    }
  })
}

///|
test "bench: cn_merge_all base + override x6" (b : @bench.T) {
  b.bench(() => {
    for s in merge_bench_conflicting {
      b.keep(
        @TailwindMerge.cn_merge_all([
          s, "px-6 text-base bg-blue-600 hover:bg-blue-700",
        ]),
      )
    }
  })
}
