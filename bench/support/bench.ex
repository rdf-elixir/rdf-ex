defmodule RDF.Bench do
  @moduledoc """
  Shared configuration and helpers for the benchmark suites under `bench/`.

  Loaded via `Code.require_file/1` by the suites rather than compiled with the
  application: the benchmarks run in `:dev`, where `test/support` isn't
  compiled, so the harness has to be self-contained.

  The suites need not be the ones of RDF.ex: a dependent package loads this
  harness from its `rdf` dependency (see `bench/README.md`). So nothing here may
  assume the project it runs in. Suites and results are found relative to the
  working directory, names come from the Mix project, and only the files of the
  harness itself are found relative to `__DIR__`.
  """

  alias Benchee.System, as: BencheeSystem

  @results_dir "bench/results"
  @default_sizes [1, 10, 100, 1_000, 10_000, 100_000]
  @default_shape_sizes [100, 10_000]
  @default_overhead_sizes [1, 1_000]

  @doc """
  The statement counts the suites run over.

  The small tiers are not decoration: the fixed per-call cost of the
  serialization layer (option validation, dispatch) is amortized into
  invisibility from ~10³ statements on, so a regression there would only show up
  at 1–10 statements.

  Override with `BENCH_SIZES`, e.g. `BENCH_SIZES=1000,1000000 mix bench serialization`.
  """
  @spec sizes :: [pos_integer]
  def sizes, do: env_sizes("BENCH_SIZES", @default_sizes)

  @doc """
  The statement counts for the shape-specific suites.

  Deliberately fewer than `sizes/0`: the bnode-heavy, escape-heavy and star
  shapes exist to exercise particular encoder paths, not to fill out the size
  matrix again.

  Override with `BENCH_SHAPE_SIZES`.
  """
  @spec shape_sizes :: [pos_integer]
  def shape_sizes, do: env_sizes("BENCH_SHAPE_SIZES", @default_shape_sizes)

  @doc """
  The statement counts for suites measuring a constant per-call overhead.

  Two tiers are enough for those: one where the overhead is the measurement, and
  one where it is amortized away. Anything above 10³ would only measure the
  encoder again.

  Override with `BENCH_OVERHEAD_SIZES`.
  """
  @spec overhead_sizes :: [pos_integer]
  def overhead_sizes, do: env_sizes("BENCH_OVERHEAD_SIZES", @default_overhead_sizes)

  defp env_sizes(var, default) do
    if sizes = System.get_env(var) do
      sizes
      |> String.split(",", trim: true)
      |> Enum.map(&(&1 |> String.trim() |> String.to_integer()))
    else
      default
    end
  end

  defp env_seconds(var, default) do
    case System.get_env(var) do
      empty when empty in [nil, ""] ->
        default

      value ->
        case value |> String.trim() |> Float.parse() do
          {seconds, ""} -> seconds
          _ -> Mix.raise("#{var} must be a number of seconds, got: #{inspect(value)}")
        end
    end
  end

  @doc """
  The subdirectory of `bench/results` this machine's runs are written to.

  Results are only comparable within one machine, so each machine gets its own
  subtree and `BENCH_LOAD` cannot reach across machines by accident.

  The key is derived from Benchee's own system detection, so it always matches
  the System table of the reports it contains, extended by the hardware model:
  Benchee stops at the chip, which doesn't separate machines that share it but
  not their cooling — a fanless MacBook Air throttles over a long run where a
  Studio doesn't.

  Override with `BENCH_MACHINE` where even that is ambiguous. It belongs in the
  shell profile of the machine in question, never in a file under
  `bench/results` — that directory is shared across machines.
  """
  @spec machine :: String.t()
  def machine do
    case System.get_env("BENCH_MACHINE") do
      empty when empty in [nil, ""] -> derived_machine()
      name -> slug(name)
    end
  end

  defp derived_machine do
    system = BencheeSystem.system(%Benchee.Suite{}).system

    [
      system.os,
      compact(model(system.os)),
      system.cpu_speed,
      "#{system.num_cores}c",
      compact(system.available_memory)
    ]
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.map_join("-", &slug/1)
  end

  defp model(:macOS) do
    # stderr is merged and discarded: system_profiler logs unrelated os_log noise there on every call
    with path when not is_nil(path) <- System.find_executable("system_profiler"),
         {output, 0} <- System.cmd(path, ~w[SPHardwareDataType], stderr_to_stdout: true),
         [_, name] <- Regex.run(~r/Model Name:\s*(.+)/, output) do
      String.trim(name)
    else
      _ -> nil
    end
  end

  defp model(_), do: nil

  defp compact(nil), do: nil
  defp compact(string), do: String.replace(string, " ", "")

  defp slug(value) do
    value
    |> to_string()
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end

  @doc """
  Runs a Benchee suite under the shared configuration.

  `slug` names the suite and, together with `machine/0`, determines where saved
  runs and reports are written (`bench/results/<machine>/<slug>-<tag>.benchee|.md`).

  Baselines are driven by environment variables, so the same script serves both
  sides of a comparison:

  - `BENCH_SAVE=<tag>` saves the run under that tag and writes a markdown report
  - `BENCH_LOAD=<tag>` loads a previously saved run for comparison
    (`BENCH_LOAD='*'` loads every saved run of the suite)

  `BENCH_TIME` and `BENCH_WARMUP` override the measurement and warmup seconds
  (fractions allowed) for a quick pass. Both sides of a comparison have to use
  the same values; the report records them, so a mismatch stays visible.
  """
  @spec run(String.t(), map | keyword, keyword) :: Benchee.Suite.t()
  def run(slug, jobs, opts \\ []) do
    Benchee.run(jobs, config(slug, opts))
  end

  defp config(slug, opts) do
    machine = machine()
    results_path = Path.join([@results_dir, machine, slug])

    opts
    |> Keyword.put_new(:warmup, env_seconds("BENCH_WARMUP", 1))
    |> Keyword.put_new(:time, env_seconds("BENCH_TIME", 3))
    # memory and reduction measurements are deterministic, so they converge in a fraction
    # of the wall-clock measurement time — and don't need shortening along with BENCH_TIME
    |> Keyword.put_new(:memory_time, 0.5)
    |> Keyword.put_new(:reduction_time, 0.5)
    |> Keyword.put_new(:title, slug)
    |> Keyword.put(:formatters, formatters(results_path, machine))
    |> put_save(results_path)
    |> put_load(results_path)
  end

  defp formatters(results_path, machine) do
    if tag = save_tag() do
      [
        Benchee.Formatters.Console,
        {RDF.Bench.Report, file: path(results_path, tag, ".md"), machine: machine}
      ]
    else
      [Benchee.Formatters.Console]
    end
  end

  defp put_save(config, results_path) do
    if tag = save_tag() do
      file = path(results_path, tag, ".benchee")
      File.mkdir_p!(Path.dirname(file))
      Keyword.put(config, :save, %{path: file, tag: tag})
    else
      config
    end
  end

  defp put_load(config, results_path) do
    case System.get_env("BENCH_LOAD") do
      empty when empty in [nil, ""] ->
        config

      tag ->
        file = path(results_path, tag, ".benchee")

        # Benchee resolves :load through Path.wildcard, so a tag that doesn't
        # exist would silently produce a plain run that looks like a comparison
        if Path.wildcard(file) == [] do
          Mix.raise("""
          no saved run to compare against at #{file}

          Saved runs are per machine and stay local — a baseline measured
          elsewhere is not available here and would not be comparable anyway.
          Re-measure it from its tag
          """)
        end

        Keyword.put(config, :load, file)
    end
  end

  defp save_tag do
    case System.get_env("BENCH_SAVE") do
      empty when empty in [nil, ""] -> nil
      tag -> tag
    end
  end

  defp path(results_path, tag, extension), do: "#{results_path}-#{tag}#{extension}"

  @doc """
  Runs `fun` with a clean temporary directory and removes it afterwards.

  The directory is named after the project, so that runs of two projects at the
  same time don't remove the files of each other. Runs of one project share it,
  which is how a run removes what a killed one left behind.

  File benchmarks measure the filesystem and the page cache alongside the
  serialization itself, so they are meaningful for comparing streaming against
  non-streaming within one run, not as absolute throughput numbers.
  """
  @spec with_tmp_dir((Path.t() -> result)) :: result when result: any
  def with_tmp_dir(fun) do
    dir = Path.join(System.tmp_dir!(), "#{Mix.Project.config()[:app]}-bench")
    File.rm_rf!(dir)
    File.mkdir_p!(dir)

    try do
      fun.(dir)
    after
      File.rm_rf!(dir)
    end
  end

  @doc """
  Labels a Benchee input by its statement count.
  """
  @spec input_name(pos_integer) :: String.t()
  def input_name(1), do: "1 statement"
  def input_name(size), do: "#{size} statements"
end
