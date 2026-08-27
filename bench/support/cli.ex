defmodule RDF.Bench.CLI do
  @moduledoc """
  Suite discovery behind the `mix bench` alias.

  Kept out of `mix.exs` and loaded via `Code.require_file/1` like the rest of
  the harness, so `bench/` stays a self-contained unit that can be copied into
  another project with nothing but a four-line alias to port.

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
    """
    Available benchmark areas:

    #{areas()}

    Available benchmark suites:

    #{suites()}

    See bench/README.md for the sizes, baseline and comparison workflow.
    """
  end

  defp areas do
    "#{@bench_dir}/*"
    |> Path.wildcard()
    |> Enum.filter(&File.dir?/1)
    |> Enum.map(&Path.basename/1)
    |> Enum.reject(&(&1 in (@internal_dirs ++ @unlisted_dirs)))
    |> Enum.sort()
    |> Enum.map_join("\n", &"  mix bench #{&1}")
  end

  defp suites do
    "#{@bench_dir}/*/*.exs"
    |> Path.wildcard()
    |> Enum.reject(&(Path.basename(Path.dirname(&1)) in (@internal_dirs ++ @unlisted_dirs)))
    |> Enum.sort()
    |> Enum.map_join("\n", fn script ->
      "  mix bench #{Path.rootname(Path.relative_to(script, @bench_dir))}"
    end)
  end
end
