Code.require_file(Path.expand("../support/setup.exs", __DIR__))

alias RDF.Bench
alias RDF.Bench.Generators

strings =
  Enum.map(Bench.sizes(), fn size ->
    graph = Generators.graph(size)
    dataset = Generators.dataset(size)

    {Bench.input_name(size),
     %{
       ntriples: RDF.NTriples.write_string!(graph),
       nquads: RDF.NQuads.write_string!(dataset),
       turtle: RDF.Turtle.write_string!(graph),
       trig: RDF.TriG.write_string!(dataset)
     }}
  end)

Bench.run(
  "serialization/decode/read_string",
  %{
    "N-Triples" => fn %{ntriples: string} -> RDF.NTriples.read_string!(string) end,
    "N-Quads" => fn %{nquads: string} -> RDF.NQuads.read_string!(string) end,
    "Turtle" => fn %{turtle: string} -> RDF.Turtle.read_string!(string) end,
    "TriG" => fn %{trig: string} -> RDF.TriG.read_string!(string) end
  },
  inputs: strings
)

# Turtle/TriG have no streaming decoder, so `stream: true` is only a dimension
# for N-Triples/N-Quads — requesting it from the others raises.
Bench.with_tmp_dir(fn dir ->
  files =
    Enum.map(strings, fn {input_name, encoded} ->
      paths =
        Map.new(encoded, fn {format, string} ->
          path = Path.join(dir, "#{format}-#{String.replace(input_name, " ", "_")}")
          File.write!(path, string)
          {format, path}
        end)

      {input_name, paths}
    end)

  Bench.run(
    "serialization/decode/read_file",
    %{
      "N-Triples (stream: false)" => fn %{ntriples: file} ->
        RDF.NTriples.read_file!(file, stream: false)
      end,
      "N-Triples (stream: true)" => fn %{ntriples: file} ->
        RDF.NTriples.read_file!(file, stream: true)
      end,
      "N-Quads (stream: false)" => fn %{nquads: file} ->
        RDF.NQuads.read_file!(file, stream: false)
      end,
      "N-Quads (stream: true)" => fn %{nquads: file} ->
        RDF.NQuads.read_file!(file, stream: true)
      end,
      "Turtle" => fn %{turtle: file} -> RDF.Turtle.read_file!(file) end,
      "TriG" => fn %{trig: file} -> RDF.TriG.read_file!(file) end
    },
    inputs: files
  )
end)
