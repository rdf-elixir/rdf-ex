defmodule RDF.Bench.Report do
  @moduledoc """
  A `Benchee.Formatter` writing GitHub-flavored Markdown reports.

  Used instead of the `benchee_markdown` package, which renders every table as
  raw HTML with inline styles — and emits an unclosed `<tr>` in its comparison
  template — which several Markdown renderers display unreadably.

  Tables are emitted unpadded, so a changed number touches exactly one line of a
  committed baseline instead of reflowing the whole table.

  Everything here builds on the public `Benchee.Conversion` API, so the reports
  don't depend on Benchee internals.
  """

  @behaviour Benchee.Formatter

  alias Benchee.Conversion
  alias Benchee.Conversion.{Count, DeviationPercent, Duration, Memory}

  @impl Benchee.Formatter
  def format(suite, opts \\ %{}) do
    Enum.join(
      [
        "# " <> (suite.configuration.title || "Benchmark"),
        "Benchmark run from #{DateTime.utc_now() |> DateTime.to_string()} UTC",
        "## System",
        system_table(suite.system, opts[:machine]),
        "## Configuration",
        configuration_table(suite.configuration),
        "## Statistics",
        statistics(suite)
      ],
      "\n\n"
    ) <> "\n"
  end

  @impl Benchee.Formatter
  def write(markdown, %{file: file}) do
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, markdown)
  end

  def write(_markdown, _opts) do
    raise """
    #{inspect(__MODULE__)} needs a file to write the report to:

        formatters: [{#{inspect(__MODULE__)}, file: "bench/results/my-report.md"}]
    """
  end

  defp statistics(suite) do
    Enum.map_join(input_names(suite), "\n\n", &input_section(suite, &1))
  end

  # `input_names` is empty for suites defined without `inputs:`
  defp input_names(%{configuration: %{input_names: []}}), do: [nil]
  defp input_names(%{configuration: %{input_names: names}}), do: names

  defp input_section(suite, input) do
    scenarios = scenarios(suite, input)
    units = Conversion.units(scenarios, suite.configuration.unit_scaling)
    run_times = measured(scenarios, :run_time_data)
    memory_usages = measured(scenarios, :memory_usage_data)
    reductions = measured(scenarios, :reductions_data)

    [
      input && "### Input: #{input}",
      run_times != [] && "#### Run Time\n\n" <> run_time_table(run_times, units),
      length(run_times) > 1 &&
        "#### Run Time Comparison\n\n" <> comparison_table(run_times, units),
      memory_usages != [] && "#### Memory Usage\n\n" <> memory_table(memory_usages, units),
      reductions != [] && "#### Reduction Count\n\n" <> reduction_table(reductions, units)
    ]
    |> Enum.filter(& &1)
    |> Enum.join("\n\n")
  end

  # A measurement that is switched off leaves statistics without values. The
  # configuration doesn't tell for every scenario: the ones of a loaded run were
  # measured with another one.
  defp measured(scenarios, data) do
    Enum.filter(scenarios, &(Map.fetch!(&1, data).statistics.sample_size > 0))
  end

  defp scenarios(suite, nil), do: suite.scenarios
  defp scenarios(suite, input), do: Enum.filter(suite.scenarios, &(&1.input_name == input))

  defp run_time_table(scenarios, units) do
    table(
      ["Name", "IPS", "Average", "Deviation", "Median", "99th %"],
      [:left, :right, :right, :right, :right, :right],
      Enum.map(scenarios, fn %{name: name, run_time_data: %{statistics: statistics}} ->
        [
          name,
          ips(statistics.ips, units),
          duration(statistics.average, units),
          DeviationPercent.format(statistics.std_dev_ratio),
          duration(statistics.median, units),
          duration(statistics.percentiles[99], units)
        ]
      end)
    )
  end

  defp comparison_table([reference | rest], units) do
    table(
      ["Name", "IPS", "Slower"],
      [:left, :right, :right],
      [[reference.name, ips(reference.run_time_data.statistics.ips, units), ""]] ++
        Enum.map(rest, fn %{name: name, run_time_data: %{statistics: statistics}} ->
          [name, ips(statistics.ips, units), factor(statistics.relative_more)]
        end)
    )
  end

  defp memory_table(scenarios, units) do
    measurement_table(scenarios, & &1.memory_usage_data.statistics, &memory(&1, units))
  end

  defp reduction_table(scenarios, units) do
    measurement_table(scenarios, & &1.reductions_data.statistics, &reductions(&1, units))
  end

  defp measurement_table([reference | rest], statistics, format) do
    average = &format.(statistics.(&1).average)

    if rest == [] do
      table(["Name", "Average"], [:left, :right], [[reference.name, average.(reference)]])
    else
      table(
        ["Name", "Average", "Factor"],
        [:left, :right, :right],
        [[reference.name, average.(reference), ""]] ++
          Enum.map(rest, fn scenario ->
            [scenario.name, average.(scenario), factor(statistics.(scenario).relative_more)]
          end)
      )
    end
  end

  defp system_table(system, machine) do
    table(
      ["System", "Value"],
      [:left, :left],
      [
        ["Machine", machine || "unknown"],
        ["Operating System", system.os],
        ["CPU Information", system.cpu_speed],
        ["Number of Available Cores", system.num_cores],
        ["Available Memory", system.available_memory],
        ["Elixir Version", system.elixir],
        ["Erlang Version", system.erlang],
        ["Benchee Version", Application.spec(:benchee, :vsn)],
        ["Commit", commit(File.cwd!(), ~w[lib src mix.exs mix.lock bench])]
      ] ++ dependency_commits() ++ harness_commit()
    )
  end

  # A dependency that is a checkout is measured in the state of its working
  # tree, which the commit of the project says nothing about. In a dependent
  # package the `rdf` one is where this harness comes from, too.
  defp dependency_commits do
    for {app, path} <- path_dependencies() do
      ["Commit of #{app}", commit(path, ~w[lib src mix.exs bench/support])]
    end
  end

  # The harness generates the inputs, so its state belongs to a measurement. It
  # needs a row of its own only where it is loaded from a checkout that is
  # neither the project nor one of its dependencies.
  defp harness_commit do
    checkouts = [File.cwd!() | Enum.map(path_dependencies(), &elem(&1, 1))]

    if Enum.any?(checkouts, &String.starts_with?(__DIR__, &1 <> "/")) do
      []
    else
      [["Commit of the harness", commit(__DIR__, ["."])]]
    end
  end

  defp path_dependencies do
    paths = Mix.Project.deps_paths()

    for {app, Mix.SCM.Path} <- Enum.sort(Mix.Project.deps_scms()), do: {app, paths[app]}
  end

  defp commit(dir, scope) do
    case System.cmd("git", ~w[rev-parse --short HEAD], cd: dir, stderr_to_stdout: true) do
      {sha, 0} -> String.trim(sha) <> if(dirty?(dir, scope), do: " (dirty)", else: "")
      _ -> "unknown"
    end
  end

  # scoped to what can affect a measurement, so unrelated edits elsewhere in the
  # working tree don't mark every report dirty
  defp dirty?(dir, scope) do
    match?(
      {output, 0} when output != "",
      System.cmd("git", ["status", "--porcelain", "--" | scope], cd: dir)
    )
  end

  defp configuration_table(configuration) do
    table(
      ["Setting", "Value"],
      [:left, :left],
      [
        [":warmup", Duration.format(configuration.warmup)],
        [":time", Duration.format(configuration.time)],
        [":memory_time", Duration.format(configuration.memory_time)],
        [":reduction_time", Duration.format(configuration.reduction_time)],
        [":max_sample_size", configuration.max_sample_size],
        [":parallel", configuration.parallel]
      ]
    )
  end

  defp ips(count, units), do: Count.format({Count.scale(count, units.ips), units.ips})

  defp duration(duration, units) do
    Duration.format({Duration.scale(duration, units.run_time), units.run_time})
  end

  defp memory(memory, units),
    do: Memory.format({Memory.scale(memory, units.memory), units.memory})

  defp reductions(count, units) do
    Count.format({Count.scale(count, units.reduction_count), units.reduction_count})
  end

  defp factor(:infinity), do: "—"
  defp factor(nil), do: ""
  defp factor(more) when is_float(more), do: "#{Float.round(more, 2)}x"
  defp factor(more), do: "#{more}x"

  defp table(headers, alignments, rows) do
    Enum.join([row(headers), separator(alignments) | Enum.map(rows, &row/1)], "\n")
  end

  defp row(cells), do: "| " <> Enum.map_join(cells, " | ", &cell/1) <> " |"

  defp separator(alignments) do
    "|" <>
      Enum.map_join(alignments, "|", fn
        :left -> " --- "
        :right -> " ---: "
      end) <> "|"
  end

  defp cell(value), do: value |> to_string() |> String.replace("|", "\\|")
end
