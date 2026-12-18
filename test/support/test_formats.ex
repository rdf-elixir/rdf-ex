defmodule RDF.Test.ReportingEncoder do
  @moduledoc """
  An encoder without declared options, which sends what it gets to the calling process.
  """

  use RDF.Serialization.Encoder, streaming: :supported

  @impl true
  def encode(data, opts \\ []) do
    send(self(), {:encode, data, opts})
    {:ok, "encoded"}
  end

  @impl true
  def stream(data, opts \\ []) do
    send(self(), {:stream, data, opts})
    ["encoded"]
  end
end

defmodule RDF.Test.StreamingEncoder do
  @moduledoc """
  An encoder with declared options which prefers streaming, unless the `:whole` option is set.
  """

  use RDF.Serialization.Encoder,
    streaming: :preferred,
    options: [whole: [type: :boolean], other: [type: :integer]],
    non_streaming_options: [:whole]

  @impl true
  def encode(data, opts \\ []) do
    send(self(), {:encode, data, opts})
    {:ok, "encoded"}
  end

  @impl true
  def stream(data, opts \\ []) do
    send(self(), {:stream, data, opts})
    ["encoded"]
  end
end

defmodule RDF.Test.StatementsEncoder do
  @moduledoc """
  An encoder of statements, which sends what it gets to the calling process.

  A list or an RDF.ex data structure is sent as it is, so that a test sees whether the
  write functions passed it unchanged. Any other enumerable is consumed into a list, as
  a real encoder would consume it, so that its errors are raised in the write function.
  """

  use RDF.Serialization.Encoder, input: :statements, streaming: :supported

  alias RDF.{Dataset, Description, Graph}

  @impl true
  def encode(statements, opts \\ []) do
    send(self(), {:encode, consume(statements), opts})
    {:ok, "encoded"}
  end

  defp consume(%struct{} = data) when struct in [Description, Graph, Dataset], do: data
  defp consume(statements) when is_list(statements), do: statements
  defp consume(statements), do: Enum.to_list(statements)

  @doc """
  Emits the statements themselves, so that a test can see what a lazy stream delivers.
  """
  @impl true
  def stream(statements, _opts \\ []) do
    Stream.map(statements, &{:encoded, &1})
  end
end

defmodule RDF.Test.ReportingDecoder do
  @moduledoc """
  A decoder without declared options, which sends what it gets to the calling process.
  """

  use RDF.Serialization.Decoder

  @impl true
  def decode(content, opts \\ []) do
    send(self(), {:decode, content, opts})
    {:ok, RDF.Dataset.new()}
  end
end

defmodule RDF.Test.GraphFormat do
  @moduledoc """
  A graph format without RDF-star support, which can only be written.
  """

  use RDF.Serialization.Format,
    name: :test_graph,
    label: "Test Graph Format",
    structure_type: :graph,
    decoder: nil,
    encoder: RDF.Test.ReportingEncoder
end

defmodule RDF.Test.DatasetFormat do
  @moduledoc """
  A dataset format without RDF-star support.
  """

  use RDF.Serialization.Format,
    name: :test_dataset,
    label: "Test Dataset Format",
    structure_type: :dataset,
    decoder: RDF.Test.ReportingDecoder,
    encoder: RDF.Test.ReportingEncoder
end

defmodule RDF.Test.StatementsGraphFormat do
  @moduledoc """
  A graph format without RDF-star support, whose encoder just needs the statements.
  """

  use RDF.Serialization.Format,
    name: :test_statements_graph,
    label: "Test Statements Graph Format",
    structure_type: :graph,
    decoder: nil,
    encoder: RDF.Test.StatementsEncoder
end

defmodule RDF.Test.StatementsDatasetFormat do
  @moduledoc """
  A dataset format without RDF-star support, whose encoder just needs the statements.
  """

  use RDF.Serialization.Format,
    name: :test_statements_dataset,
    label: "Test Statements Dataset Format",
    structure_type: :dataset,
    decoder: nil,
    encoder: RDF.Test.StatementsEncoder
end

defmodule RDF.Test.StreamingFormat do
  @moduledoc """
  A graph format with RDF-star support, whose encoder prefers streaming.
  """

  use RDF.Serialization.Format,
    name: :test_streaming,
    label: "Test Streaming Format",
    structure_type: :graph,
    rdf_star_support: true,
    decoder: nil,
    encoder: RDF.Test.StreamingEncoder
end

defmodule RDF.Test.ReadOnlyFormat do
  @moduledoc """
  A dataset format, which can only be read.
  """

  use RDF.Serialization.Format,
    name: :test_read_only,
    structure_type: :dataset,
    decoder: RDF.Test.ReportingDecoder,
    encoder: nil
end

defmodule RDF.Test.RegisteredFormat do
  @moduledoc """
  A dataset format which `RDF.Serialization` knows through the `:additional_formats`
  configuration in `config/test.exs` only.
  """

  use RDF.Serialization.Format,
    name: :test_registered,
    name_aliases: ["registered", "test_colliding"],
    label: "Registered Test Format",
    iri: "http://example.com/formats/registered",
    media_types: ["application/x-test-registered", "application/x-test-colliding"],
    extensions: ["registered", "colliding", "shared"],
    structure_type: :dataset,
    decoder: RDF.Test.ReportingDecoder,
    encoder: RDF.Test.ReportingEncoder
end

defmodule RDF.Test.CollidingFormat do
  @moduledoc """
  A graph format which is configured as the last of the `:additional_formats` and collides
  with the formats before it on every axis.

  Its name, canonical media type and first extension are further values of
  `RDF.Test.RegisteredFormat`, where it wins by rank. Its further values are values of
  `RDF.Turtle` and `RDF.Test.RegisteredFormat` and its IRI is the one of `RDF.Turtle`, where
  it loses by rank or by the order of the declarations.
  """

  use RDF.Serialization.Format,
    name: :test_colliding,
    name_aliases: ["turtle", "ttl", "test_registered", "registered"],
    label: "Colliding Test Format",
    iri: "http://www.w3.org/ns/formats/Turtle",
    media_types: [
      "application/x-test-colliding",
      "text/turtle",
      "application/x-turtle",
      "application/x-test-registered"
    ],
    extensions: ["colliding", "ttl", "registered", "shared"],
    structure_type: :graph,
    decoder: nil,
    encoder: RDF.Test.ReportingEncoder
end
