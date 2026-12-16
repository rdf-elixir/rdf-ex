Code.require_file(Path.expand("../support/setup.exs", __DIR__))

alias RDF.Bench
alias RDF.Serialization

# Lookups scan the declared formats in the order of their declaration: the four formats
# of RDF.ex first, then the formats of other packages, which aren't loadable here. The
# position of a format in that list is the first dimension: RDF.Turtle is first, RDF.NQuads
# the last built-in one. The second dimension is the rank of the match: a format is found
# by its name, canonical media type or first extension as soon as the scan reaches it,
# while a match by a name alias or a further media type has to look at all declared
# formats first, like a miss, and so pays for the modules which can't be loaded. Any
# change to the registry lookup is measured against these numbers.
Bench.run(
  "serialization/registry/lookup",
  %{
    "format/1 (first)" => fn -> Serialization.format(:turtle) end,
    "format/1 (last)" => fn -> Serialization.format(:nquads) end,
    "format/1 (miss)" => fn -> Serialization.format(:unknown) end,
    "format/1 (string)" => fn -> Serialization.format("turtle") end,
    "format/1 (alias)" => fn -> Serialization.format(:ttl) end,
    "format_by_media_type/1 (first)" => fn ->
      Serialization.format_by_media_type("text/turtle")
    end,
    "format_by_media_type/1 (last)" => fn ->
      Serialization.format_by_media_type("application/n-quads")
    end,
    "format_by_media_type/1 (miss)" => fn ->
      Serialization.format_by_media_type("application/unknown")
    end,
    "format_by_media_type/1 (parameter)" => fn ->
      Serialization.format_by_media_type("text/turtle; charset=utf-8")
    end,
    "format_by_media_type/1 (alias)" => fn ->
      Serialization.format_by_media_type("application/x-turtle")
    end,
    "format_by_extension/1 (first)" => fn -> Serialization.format_by_extension("ttl") end,
    "format_by_extension/1 (last)" => fn -> Serialization.format_by_extension("nq") end,
    "format_by_extension/1 (miss)" => fn -> Serialization.format_by_extension("unknown") end,
    "format_by_iri/1 (last)" => fn ->
      Serialization.format_by_iri("http://www.w3.org/ns/formats/N-Quads")
    end,
    "available_formats/0" => fn -> Serialization.available_formats() end
  }
)
