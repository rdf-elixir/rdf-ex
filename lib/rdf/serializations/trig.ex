defmodule RDF.TriG do
  @moduledoc """
  `RDF.TriG` provides support for the TriG serialization format.

  See `RDF.TriG.Decoder` and `RDF.TriG.Encoder` for the available options
  on the read and write functions.

  For more on TriG see <https://www.w3.org/TR/rdf12-trig/>.
  """

  use RDF.Serialization.Format,
    name: :trig,
    label: "TriG",
    iri: "http://www.w3.org/ns/formats/TriG",
    media_types: ["application/trig", "application/x-trig"],
    extensions: ["trig"],
    structure_type: :dataset,
    rdf_star_support: true
end
