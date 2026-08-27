Code.require_file(Path.expand("../support/setup.exs", __DIR__))

alias RDF.Bench
alias RDF.Serialization

# Lookups scan the hardcoded @formats list in declaration order, so the position
# of a format in that list is the interesting dimension: RDF.Turtle is first,
# RDF.NQuads the last loadable entry (RDF.XML isn't loadable here), and a miss
# traverses the whole list. Any change to the registry lookup is measured against
# these numbers.
Bench.run(
  "serialization/registry/lookup",
  %{
    "format/1 (first)" => fn -> Serialization.format(:turtle) end,
    "format/1 (last)" => fn -> Serialization.format(:nquads) end,
    "format/1 (miss)" => fn -> Serialization.format(:unknown) end,
    "format_by_media_type/1 (first)" => fn ->
      Serialization.format_by_media_type("text/turtle")
    end,
    "format_by_media_type/1 (last)" => fn ->
      Serialization.format_by_media_type("application/n-quads")
    end,
    "format_by_media_type/1 (miss)" => fn ->
      Serialization.format_by_media_type("application/unknown")
    end,
    "format_by_extension/1 (first)" => fn -> Serialization.format_by_extension("ttl") end,
    "format_by_extension/1 (last)" => fn -> Serialization.format_by_extension("nq") end,
    "format_by_extension/1 (miss)" => fn -> Serialization.format_by_extension("unknown") end,
    "available_formats/0" => fn -> Serialization.available_formats() end
  }
)
