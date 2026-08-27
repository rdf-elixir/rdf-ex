defmodule RDF.Bench.Generators do
  @moduledoc """
  Deterministic synthetic graphs and datasets for the benchmark suites.

  Determinism is a requirement, not a nicety: a baseline run and the comparison
  run against it have to measure byte-identical inputs, or part of the measured
  difference is input noise. Everything here is therefore derived from the
  statement index — no RNG at all, so reproducibility doesn't even depend on the
  `:rand` implementation — and blank nodes carry explicit labels instead of the
  `:erlang.unique_integer` based ones of `RDF.BlankNode.new/0`, which would
  change the encoded output size between runs.

  ## Shapes

  - `:flat` — IRI subjects with five properties each, objects cycling through
    IRIs and the common literal datatypes. The default shape for the size matrix.
  - `:bnodes` — exercises all three blank node rendering paths of the
    Turtle/TriG encoder: unreferenced (subject property list), referenced once
    (inlined `[...]`) and referenced twice (labeled `_:b`).
  - `:star` — asserted quoted triples with annotations, exercising the
    `CompactStarGraph` folding of the encoder.
  - `:escapes` — the paths the `:flat` shape never reaches: literals needing
    quote, backslash, control character and non-ASCII escaping, and IRIs that
    fall back to `<...>` because their local name fails `pn_local` validation or
    because they sit outside the declared prefixes.
  """

  alias RDF.{Dataset, Graph, XSD}

  @base "http://example.com/"
  @prefixes [ex: @base]
  @per_subject 5
  @graphs 5
  @shapes [:flat, :bnodes, :star, :escapes]
  @other_base "http://other.example.org/vocab#"

  @doc """
  The available graph shapes.
  """
  @spec shapes :: [atom]
  def shapes, do: @shapes

  @doc """
  Generates a `RDF.Graph` with exactly `size` statements.
  """
  @spec graph(pos_integer, atom) :: Graph.t()
  def graph(size, shape \\ :flat) do
    Graph.new(triples(size, shape), prefixes: @prefixes)
  end

  @doc """
  Generates a `RDF.Dataset` with exactly `size` statements, spread over a default
  graph and #{@graphs - 1} named graphs.
  """
  @spec dataset(pos_integer, atom) :: Dataset.t()
  def dataset(size, shape \\ :flat) do
    size
    |> triples(shape)
    |> Enum.with_index()
    |> Enum.group_by(fn {_, index} -> graph_name(div(index, @per_subject)) end, &elem(&1, 0))
    |> Enum.reduce(Dataset.new(), fn {graph_name, triples}, dataset ->
      Dataset.add(dataset, Graph.new(triples, name: graph_name, prefixes: @prefixes))
    end)
  end

  @doc """
  Generates exactly `size` distinct triples of the given shape.
  """
  @spec triples(pos_integer, atom) :: [RDF.Triple.t()]
  def triples(size, shape \\ :flat) do
    0
    |> Stream.iterate(&(&1 + 1))
    |> Stream.flat_map(&group(shape, &1))
    |> Enum.take(size)
  end

  defp group(:flat, index) do
    [{subject(div(index, @per_subject)), predicate(rem(index, @per_subject)), object(index)}]
  end

  defp group(:bnodes, index) do
    bnode = bnode(index)

    case rem(index, 3) do
      # referenced once -> inlined as [...]
      0 ->
        [
          {subject(index), predicate(0), bnode},
          {bnode, predicate(1), object(index)},
          {bnode, predicate(2), object(index + 1)}
        ]

      # referenced twice -> rendered as a labeled _:b
      1 ->
        [
          {subject(index), predicate(0), bnode},
          {subject(index), predicate(1), bnode},
          {bnode, predicate(2), object(index)}
        ]

      # unreferenced -> rendered as a subject property list
      2 ->
        [
          {bnode, predicate(1), object(index)},
          {bnode, predicate(2), object(index + 1)}
        ]
    end
  end

  defp group(:escapes, index) do
    [
      {subject(div(index, @per_subject)), escaped_predicate(rem(index, @per_subject)),
       escaped_object(index)}
    ]
  end

  defp group(:star, index) do
    quoted = {subject(index), predicate(0), object(index)}

    [
      quoted,
      {quoted, predicate(1), XSD.double(0.9)},
      {quoted, predicate(2), object(index + 1)}
    ]
  end

  defp subject(index), do: iri("S#{index}")

  defp predicate(index), do: iri("p#{index}")

  defp bnode(index), do: RDF.bnode("b#{index}")

  defp object(index) do
    case rem(index, 5) do
      0 -> iri("O#{index}")
      1 -> RDF.literal("value #{index}")
      2 -> XSD.integer(index)
      3 -> RDF.literal("Wert #{index}", language: "de")
      4 -> XSD.date(Date.add(~D[2026-01-01], rem(index, 365)))
    end
  end

  # the last predicate of every subject sits outside the declared prefixes, so
  # the encoder has to fall back to <...> in the predicate position too
  defp escaped_predicate(index) when index == @per_subject - 1,
    do: RDF.iri(@other_base <> "p#{index}")

  defp escaped_predicate(index), do: predicate(index)

  defp escaped_object(index) do
    case rem(index, 5) do
      0 -> RDF.literal(~s(quote " backslash \\ #{index}))
      1 -> RDF.literal("line\nbreak\ttab\r #{index}")
      2 -> RDF.literal("Ünïcödé — Ζεύς — 日本語 #{index}")
      3 -> RDF.literal("control \u0001\u001F #{index}", language: "de")
      # a local name with a slash, which PrefixMap refuses to abbreviate, so the encoder falls back to <...>
      4 -> iri("path/to/O#{index}")
    end
  end

  defp graph_name(index) do
    case rem(index, @graphs) do
      0 -> nil
      graph -> iri("G#{graph}")
    end
  end

  defp iri(local_name), do: RDF.iri(@base <> local_name)
end
