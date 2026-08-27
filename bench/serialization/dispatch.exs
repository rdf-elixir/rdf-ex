Code.require_file(Path.expand("../support/setup.exs", __DIR__))

alias RDF.Bench
alias RDF.Bench.Generators
alias RDF.Serialization

# What the generic `RDF.Serialization` entry points cost over calling a format
# module directly: format resolution by name, by media type and by file
# extension, plus whatever option handling sits in between. That difference is a
# constant per call, so it is the whole measurement at one statement and gone at
# a thousand — which is why this suite runs over `overhead_sizes/0` rather than
# the full matrix.

data =
  Enum.map(Bench.overhead_sizes(), fn size ->
    graph = Generators.graph(size)

    {Bench.input_name(size),
     %{
       graph: graph,
       turtle: RDF.Turtle.write_string!(graph),
       ntriples: RDF.NTriples.write_string!(graph)
     }}
  end)

Bench.run(
  "serialization/dispatch/string",
  %{
    "Turtle.read_string!/1" => fn %{turtle: string} -> RDF.Turtle.read_string!(string) end,
    "Serialization.read_string!/2 (format)" => fn %{turtle: string} ->
      Serialization.read_string!(string, format: :turtle)
    end,
    "Serialization.read_string!/2 (media_type)" => fn %{turtle: string} ->
      Serialization.read_string!(string, media_type: "text/turtle")
    end,
    "NTriples.read_string!/1" => fn %{ntriples: string} ->
      RDF.NTriples.read_string!(string)
    end,
    "Serialization.read_string!/2 (format, NT)" => fn %{ntriples: string} ->
      Serialization.read_string!(string, format: :ntriples)
    end,
    "Turtle.write_string!/1" => fn %{graph: graph} -> RDF.Turtle.write_string!(graph) end,
    "Serialization.write_string!/2 (format)" => fn %{graph: graph} ->
      Serialization.write_string!(graph, format: :turtle)
    end,
    "NTriples.write_string!/1" => fn %{graph: graph} -> RDF.NTriples.write_string!(graph) end,
    "Serialization.write_string!/2 (format, NT)" => fn %{graph: graph} ->
      Serialization.write_string!(graph, format: :ntriples)
    end
  },
  inputs: data
)

# The file entry points additionally resolve the format from the extension and
# decide whether to stream — two policy decisions the direct format functions
# don't make, and the ones most likely to move when the dispatch layer changes.
Bench.with_tmp_dir(fn dir ->
  files =
    Enum.map(data, fn {input_name, %{turtle: turtle, ntriples: ntriples}} ->
      suffix = String.replace(input_name, " ", "_")

      paths =
        Map.new([{"ttl", turtle}, {"nt", ntriples}], fn {extension, content} ->
          path = Path.join(dir, "#{suffix}.#{extension}")
          File.write!(path, content)
          {String.to_atom(extension), path}
        end)

      {input_name, paths}
    end)

  Bench.run(
    "serialization/dispatch/file",
    %{
      "Turtle.read_file!/1" => fn %{ttl: file} -> RDF.Turtle.read_file!(file) end,
      "Serialization.read_file!/1 (by extension)" => fn %{ttl: file} ->
        Serialization.read_file!(file)
      end,
      "NTriples.read_file!/1" => fn %{nt: file} -> RDF.NTriples.read_file!(file) end,
      "Serialization.read_file!/1 (by extension, NT)" => fn %{nt: file} ->
        Serialization.read_file!(file)
      end
    },
    inputs: files
  )
end)
