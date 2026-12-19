defmodule RDF.Bench.CLI do
  @moduledoc """
  Suite discovery behind the `mix bench` alias.

  Kept out of `mix.exs` and loaded via `Code.require_file/1` like the rest of
  the harness, so the alias is a four-line shim, here and in a dependent
  package, which loads the harness from its `rdf` dependency instead of copying
  it (see `bench/README.md`). The suites are therefore the ones below the
  working directory, not the ones beside this file.

  Deliberately independent of the rest of the harness: every suite script loads
  `setup.exs` itself, so this module only resolves arguments to script paths and
  requires them.

  Also reachable without the alias — `mix run bench/support/run.exs <area>` —
  which is what you need wherever `mix.exs` doesn't carry the alias, most
  importantly when running the current suites against an older checkout to
  re-measure a baseline there.
  """

  @bench_dir "bench"

  @internal_dirs ~w[support results]
  @unlisted_dirs ~w[local]

  @spec main([String.t()]) :: :ok
  def main(args) do
    case Enum.flat_map(args, &scripts/1) do
      [] -> list(args)
      scripts -> Enum.each(scripts, &Code.require_file/1)
    end

    :ok
  end

  defp scripts(arg) do
    arg =
      arg
      |> String.trim_leading(@bench_dir <> "/")
      |> String.trim_trailing(".exs")

    if runnable?(arg) do
      "#{@bench_dir}/#{arg}.exs"
      |> Path.wildcard()
      |> Enum.concat(Path.wildcard("#{@bench_dir}/#{arg}/*.exs"))
      |> Enum.uniq()
      |> Enum.sort()
    else
      []
    end
  end

  defp runnable?(arg) do
    case Path.split(arg) do
      [] -> false
      [first | _] -> first not in @internal_dirs
    end
  end

  defp list([]), do: Mix.shell().info(listing())

  defp list(args) do
    Mix.raise("no benchmark suites found for #{Enum.join(args, ", ")}\n\n" <> listing())
  end

  defp listing do
    suites = suites()

    """
    Available benchmark areas:

    #{commands(areas(suites))}

    Available benchmark suites:

    #{commands(suites)}

    See bench/README.md for the sizes, baseline and comparison workflow.
    """
  end

  # An area is a directory with a suite. What a project keeps beside its suites,
  # the documents they read for instance, is not offered as one.
  defp areas(suites), do: suites |> Enum.map(&Path.dirname/1) |> Enum.uniq()

  defp suites do
    "#{@bench_dir}/*/*.exs"
    |> Path.wildcard()
    |> Enum.map(&Path.rootname(Path.relative_to(&1, @bench_dir)))
    |> Enum.reject(&(Path.dirname(&1) in (@internal_dirs ++ @unlisted_dirs)))
    |> Enum.sort()
  end

  defp commands(names), do: Enum.map_join(names, "\n", &"  mix bench #{&1}")
end
