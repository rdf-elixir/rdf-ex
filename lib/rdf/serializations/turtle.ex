defmodule RDF.Turtle do
  @moduledoc """
  `RDF.Turtle` provides support for the Turtle serialization format.

  See `RDF.Turtle.Decoder` and `RDF.Turtle.Encoder` for the available options
  on the read and write functions.

  For more on Turtle see <https://www.w3.org/TR/turtle/>.
  """

  use RDF.Serialization.Format,
    name: :turtle,
    name_aliases: ["ttl"],
    label: "Turtle",
    iri: "http://www.w3.org/ns/formats/Turtle",
    media_types: ["text/turtle", "application/x-turtle"],
    extensions: ["ttl"],
    structure_type: :graph,
    rdf_star_support: true
end
