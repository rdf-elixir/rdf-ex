# Benchmarks

[Benchee](https://github.com/bencheeorg/benchee)-based benchmark suites, organized
by area. They are a manual tool for guiding and guarding performance work — there
is deliberately no CI gating, since shared runners are far too noisy for it.

## Running

```sh
mix bench                          # list the available areas and suites
mix bench serialization            # run every suite of an area
mix bench serialization/encode     # run a single suite
```

The alias is a four-line shim in `mix.exs`; everything it does lives in
`bench/support/cli.ex`. Where the alias isn't available — most importantly when
running these suites against an older checkout to re-measure a baseline there —
the same entry point is reachable directly, and a single suite always is:

```sh
mix run bench/support/run.exs serialization
mix run bench/serialization/encode.exs
```

Benchmarks run in `MIX_ENV=dev`.

Note that `:optimize_regexes` defaults to `false`, so the measured configuration
is the default one, not the tuned one.

## Sizes

Suites run over these statement counts, overridable per run:

```sh
BENCH_SIZES=1000,1000000 mix bench serialization
BENCH_SHAPE_SIZES=1000 mix bench serialization/shapes
BENCH_OVERHEAD_SIZES=1 mix bench serialization/dispatch
```

The default tiers are 1, 10, 10², 10³, 10⁴ and 10⁵ statements. The small tiers
matter as much as the large ones: the fixed per-call cost of the serialization
layer — option handling, dispatch — is amortized into invisibility from about
10³ statements on. A change that triples the cost of serializing a single small
description is invisible in every tier above it.

10⁶ is opt-in via `BENCH_SIZES`, because at Benchee's default runtime it yields
very few iterations and correspondingly noisy numbers.

The shape and dispatch suites run over their own, smaller tiers: those exist to
reach particular code paths and to isolate a constant per-call cost, not to fill
out the size matrix a second time.

A full `mix bench serialization` takes roughly half an hour at the shared
`warmup: 1 / time: 3` configuration. For a quick pass, shorten both:

```sh
BENCH_WARMUP=0 BENCH_TIME=0.5 mix bench serialization
```

Fractions are allowed. Memory and reduction measurement stay at 0.5 s each —
they are deterministic and converge immediately. Both sides of a comparison have
to use the same values; the report records them in its configuration table, so a
mismatch stays visible.

## Results are per machine and stay local

Wall-clock results are only comparable within one machine, which makes a
published set of numbers a record of one afternoon on one laptop rather than a
property of the library. Results are therefore not committed: `bench/results` is
git-ignored in its entirety, and every machine writes into its own subtree below
it.

```
bench/results/<machine>/serialization/decode/read_string-baseline.md
```

The machine key is derived from Benchee's own system detection, so it always
matches the System table of the reports it contains, extended by the hardware
model — Benchee stops at the chip, and a chip does not determine sustained
throughput (a fanless MacBook Air throttles over a long run where a Studio with
the same chip does not). It comes out as e.g.
`macos-macbookair-apple-m5-10c-32gb`. Where even that is ambiguous, override it
with `BENCH_MACHINE`; that belongs in the shell profile of the machine in
question, never in a file under `bench/results`, which may well be shared across
machines.

The upside of the layout is structural rather than cosmetic: `BENCH_LOAD` cannot
reach across machines by accident, because it only ever resolves inside the
current machine's subtree.

## Baselines and comparisons

Benchee's save/load mechanism drives the before/after workflow, so the same
script serves both sides of a comparison. Capture a baseline:

```sh
BENCH_SAVE=baseline mix bench serialization
```

This writes `<suite>-baseline.benchee` (the machine-readable run, what
`BENCH_LOAD` consumes) plus `<suite>-baseline.md` (the readable report) into the
current machine's results subtree. Without `BENCH_SAVE` nothing is written — a
casual run never touches the working tree.

After a change, compare against it:

```sh
BENCH_LOAD=baseline mix bench serialization
```

The loaded scenarios appear in the comparison tables next to the current run. To
record the new side as well, combine both: `BENCH_SAVE=after BENCH_LOAD=baseline`.
`BENCH_LOAD='*'` loads every saved run of a suite. Loading a tag that has no
saved run fails instead of quietly producing a plain run that looks like a
comparison.

### Re-measuring a baseline

A baseline you don't have locally is not lost, it just has to be measured again:
check out the tag it was taken at and re-run the suite. That is what the tag is
for, and it is why baselines are captured at tagged commits. If the suites have
grown since, copy `bench/` over the old checkout and use
`mix run bench/support/run.exs`, which does not need the alias to exist there.

### Reading the numbers

**Wall-clock results are only comparable within one machine** — and only really
between runs under comparable load. They also depend on the Benchee version that
wrote the saved run. On a fanless machine they additionally depend on thermal
state: a full area run is around half an hour of continuous CPU, so the tail of
a run is measured on a hotter chip than its head, and a re-measurement taken
right after another run is not comparable to one taken cold.

Reduction counts are the portable signal: they are near-deterministic, unaffected
by CPU throttling, thermal state or background load, and a change in them is a
change in the work done rather than in the weather. Memory usage behaves the
same way and catches allocation regressions that wall clock may hide. Both are
enabled in the shared configuration; when a comparison is ambiguous, trust the
reductions.

## Layout

```
bench/
├── support/      shared harness: CLI, Benchee configuration, generators, report formatter
├── results/      per-machine subtrees; git-ignored
├── serialization/
└── query/
```

Suites use the generators in `bench/support/generators.ex` rather than fixture
files. They are deterministic by construction — everything derives from the
statement index, with no RNG at all and explicit blank node labels — because a
baseline and the run compared against it have to measure byte-identical inputs,
or part of the difference is just input noise.

A directory below `bench/` is listed as an area when it holds a suite. What else
lies there, the documents that suites read for instance, is not offered.

Ad-hoc benchmarks written while working on something specific belong in
`bench/local/`, which is git-ignored. They are runnable (`mix bench local/foo`)
but not listed. Only suites meant to be re-run against future changes are
committed.

## Use in dependent packages

A package that depends on RDF.ex doesn't copy `bench/support/`. It keeps its own
suites and loads the harness from its `rdf` dependency, so that a fix of the
harness is made once. The dependency has to be a checkout of RDF.ex for that,
since the harness is not part of the Hex package; the packages of the RDF.ex
family take one from `../rdf` with `RDF_EX_PACKAGES_SRC=LOCAL`.

Such a package carries:

- `{:benchee, "~> 1.5", only: :dev}` among its dependencies, and `/bench/local/`
  and `/bench/results` in its `.gitignore`
- a loader as its `bench/support/setup.exs`:

  ```elixir
  support =
    case System.get_env("RDF_BENCH_SUPPORT") do
      empty when empty in [nil, ""] -> Path.join(Mix.Project.deps_paths()[:rdf], "bench/support")
      dir -> dir
    end

  unless File.regular?(Path.join(support, "setup.exs")) do
    Mix.raise("""
    no benchmark harness at #{support}

    The benchmarks use the harness of RDF.ex. Run them with a checkout of RDF.ex as the
    rdf dependency (RDF_EX_PACKAGES_SRC=LOCAL), or set RDF_BENCH_SUPPORT to the
    bench/support directory of such a checkout.
    """)
  end

  Code.require_file(Path.join(support, "cli.ex"))
  Code.require_file(Path.join(support, "setup.exs"))
  ```

- the `bench` alias in its `mix.exs`, which requires this loader where the one
  of RDF.ex requires `cli.ex`
- its suites under `bench/<area>/`, which start like the ones here, with
  `Code.require_file(Path.expand("../support/setup.exs", __DIR__))`

Everything above holds for such a package as it does here. The harness looks
for the suites and the results below the working directory, and it names the
temporary directory of the file suites after the project, so that runs of two
projects at the same time keep their files.

A report names the commit of the project the suites run in. A dependency that is
a checkout is measured in the state of its working tree, so each of them gets a
row of its own, `Commit of rdf` first of all, which is also the state of the
harness.

`RDF_BENCH_SUPPORT` names the `bench/support` directory of a checkout where the
dependency has none: in an older checkout of the package, whose `rdf` comes from
Hex. Its `mix.exs` doesn't carry the alias either, so copy `bench/` of the
package over it and name both:

```sh
RDF_BENCH_SUPPORT=../rdf/bench/support \
  BENCH_SAVE=baseline mix run ../rdf/bench/support/run.exs serialization
```

The report of such a run has a row for the commit of the harness, which no
dependency stands for there.
