Code.require_file(Path.expand("../support/setup.exs", __DIR__))

alias RDF.Bench
alias RDF.Bench.Generators

data =
  Enum.map(Bench.sizes(), fn size ->
    {Bench.input_name(size), %{graph: Generators.graph(size), dataset: Generators.dataset(size)}}
  end)

Bench.run(
  "serialization/encode/write_string",
  %{
    "N-Triples" => fn %{graph: graph} -> RDF.NTriples.write_string!(graph) end,
    "N-Quads" => fn %{dataset: dataset} -> RDF.NQuads.write_string!(dataset) end,
    "Turtle" => fn %{graph: graph} -> RDF.Turtle.write_string!(graph) end,
    "TriG" => fn %{dataset: dataset} -> RDF.TriG.write_string!(dataset) end
  },
  inputs: data
)

# `write_file!` streams by default where the encoder supports it, so the
# `stream:` values are given explicitly here. Turtle/TriG raise on `stream: true`.
# `force: true` is required because the default file mode is [:write, :exclusive]
# and every iteration writes to the same path.
Bench.with_tmp_dir(fn dir ->
  file = &Path.join(dir, &1)

  Bench.run(
    "serialization/encode/write_file",
    %{
      "N-Triples (stream: false)" => fn %{graph: graph} ->
        RDF.NTriples.write_file!(graph, file.("nt-plain"), stream: false, force: true)
      end,
      "N-Triples (stream: :iodata)" => fn %{graph: graph} ->
        RDF.NTriples.write_file!(graph, file.("nt-iodata"), stream: :iodata, force: true)
      end,
      "N-Triples (stream: :string)" => fn %{graph: graph} ->
        RDF.NTriples.write_file!(graph, file.("nt-string"), stream: :string, force: true)
      end,
      "N-Quads (stream: false)" => fn %{dataset: dataset} ->
        RDF.NQuads.write_file!(dataset, file.("nq-plain"), stream: false, force: true)
      end,
      "N-Quads (stream: :iodata)" => fn %{dataset: dataset} ->
        RDF.NQuads.write_file!(dataset, file.("nq-iodata"), stream: :iodata, force: true)
      end,
      "N-Quads (stream: :string)" => fn %{dataset: dataset} ->
        RDF.NQuads.write_file!(dataset, file.("nq-string"), stream: :string, force: true)
      end,
      "Turtle" => fn %{graph: graph} ->
        RDF.Turtle.write_file!(graph, file.("ttl"), force: true)
      end,
      "TriG" => fn %{dataset: dataset} ->
        RDF.TriG.write_file!(dataset, file.("trig"), force: true)
      end
    },
    inputs: data
  )
end)

# The encoder-level stream, isolated from the file system: this is the measurement
# the streaming defaults per format and direction are decided on.
Bench.run(
  "serialization/encode/write_stream",
  %{
    "N-Triples (mode: :string)" => fn %{graph: graph} ->
      graph |> RDF.NTriples.write_stream(mode: :string) |> Stream.run()
    end,
    "N-Triples (mode: :iodata)" => fn %{graph: graph} ->
      graph |> RDF.NTriples.write_stream(mode: :iodata) |> Stream.run()
    end,
    "N-Quads (mode: :string)" => fn %{dataset: dataset} ->
      dataset |> RDF.NQuads.write_stream(mode: :string) |> Stream.run()
    end,
    "N-Quads (mode: :iodata)" => fn %{dataset: dataset} ->
      dataset |> RDF.NQuads.write_stream(mode: :iodata) |> Stream.run()
    end
  },
  inputs: data
)
