Code.require_file(Path.expand("../support/setup.exs", __DIR__))

alias RDF.Bench
alias RDF.Bench.Generators

# These shapes target specific encoder paths — the ref-counting in BnodeInfo, the
# annotation folding of CompactStarGraph, the quoting and prefixed-name fallback
# paths — rather than the size matrix, which decode.exs/encode.exs cover with the
# flat shape.
shapes = [:bnodes, :escapes] ++ if RDF.star?(), do: [:star], else: []

data =
  for shape <- shapes, size <- Bench.shape_sizes() do
    {"#{shape} / #{Bench.input_name(size)}",
     %{graph: Generators.graph(size, shape), dataset: Generators.dataset(size, shape)}}
  end

Bench.run(
  "serialization/shapes/encode",
  %{
    "N-Triples" => fn %{graph: graph} -> RDF.NTriples.write_string!(graph) end,
    "N-Quads" => fn %{dataset: dataset} -> RDF.NQuads.write_string!(dataset) end,
    "Turtle" => fn %{graph: graph} -> RDF.Turtle.write_string!(graph) end,
    "TriG" => fn %{dataset: dataset} -> RDF.TriG.write_string!(dataset) end
  },
  inputs: data
)

strings =
  Enum.map(data, fn {input_name, %{graph: graph, dataset: dataset}} ->
    {input_name,
     %{
       ntriples: RDF.NTriples.write_string!(graph),
       nquads: RDF.NQuads.write_string!(dataset),
       turtle: RDF.Turtle.write_string!(graph),
       trig: RDF.TriG.write_string!(dataset)
     }}
  end)

Bench.run(
  "serialization/shapes/decode",
  %{
    "N-Triples" => fn %{ntriples: string} -> RDF.NTriples.read_string!(string) end,
    "N-Quads" => fn %{nquads: string} -> RDF.NQuads.read_string!(string) end,
    "Turtle" => fn %{turtle: string} -> RDF.Turtle.read_string!(string) end,
    "TriG" => fn %{trig: string} -> RDF.TriG.read_string!(string) end
  },
  inputs: strings
)
