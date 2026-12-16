///|
/// Hot-path microbenchmarks for the Tailwind compiler (`moon bench`).

///|
let hot_corpus : Array[String] = [
  "flex items-center justify-between gap-x-4 gap-y-2 px-4 py-2.5", "w-64 h-12 min-w-0 max-w-md flex-1 shrink-0",
  "-mt-2 ml-4 mr-2 inset-0 size-8 w-[180px] h-[32px]", "text-sm font-medium leading-6 tracking-tight truncate",
  "bg-blue-600 text-white border border-slate-200 rounded-lg shadow-md", "bg-red-500/50 border-2 border-blue-500 rounded-full ring-2 ring-offset-2",
  "bg-[#1e293b] text-[#f8fafc] rounded-[10px] opacity-80 backdrop-blur-md cursor-pointer",
  "grid grid-cols-2 gap-3 col-span-2 row-start-1", "hover:bg-blue-700 focus-visible:ring-2 dark:bg-slate-900 md:w-96 disabled:opacity-50",
  "translate-x-1/2 -rotate-6 scale-110 brightness-90 grayscale-50", "transition-colors duration-150 ease-out",
  "@container/card group/card peer/input @md/card:w-96 group-hover/card:underline p-2!",
]

///|
test "bench: parse_tw_classes cold corpus (12 class strings)" (b : @bench.T) {
  let design = @tokens.default_design_system()
  b.bench(() => {
    for cls in hot_corpus {
      b.keep(@Tailwind.parse_tw_classes(cls, design~))
    }
  })
}

///|
test "bench: resolve 12 compiled lists (default font fallback)" (b : @bench.T) {
  let design = @tokens.default_design_system()
  let lists = hot_corpus.map(c => @Tailwind.parse_tw_classes(c, design~))
  let ctx = { ..@Tailwind.TwContext::default(), dark: true, }
  b.bench(() => {
    for l in lists {
      b.keep(l.resolve(ctx, design~))
    }
  })
}

///|
test "bench: TailwindSheet add + to_css (12 class strings)" (b : @bench.T) {
  b.bench(() => {
    let sheet = @Tailwind.TailwindSheet::new()
    for cls in hot_corpus {
      sheet.add_classes(cls)
    }
    b.keep(sheet.to_css())
  })
}

///|
test "bench: css_escape_class x12 variant tokens" (b : @bench.T) {
  let toks = [
    "hover:bg-blue-700", "md:w-1/2", "bg-[#1e293b]", "2xl:p-4", "group-hover/card:underline",
    "p-2!", "w-[180px]", "@md/card:w-96", "focus-visible:ring-2", "dark:bg-slate-900",
    "translate-x-1/2", "px-4",
  ]
  b.bench(() => {
    for t in toks {
      b.keep(@Tailwind.css_escape_class(t))
    }
  })
}
