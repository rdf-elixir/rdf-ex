defmodule RDF.Turtle.Encoder do
  alias RDF.TurtleTriG

  @moduledoc """
  An encoder for Turtle serializations of RDF.ex data structures.

  As for all encoders of `RDF.Serialization.Format`s, you normally won't use these
  functions directly, but via one of the `write_` functions on the `RDF.Turtle`
  format module or the generic `RDF.Serialization` module.

  ## Options

  #{NimbleOptions.docs(TurtleTriG.Encoder.options(:turtle))}
  """

  use RDF.Serialization.Encoder, options: TurtleTriG.Encoder.options(:turtle)

  alias RDF.Graph

  @impl RDF.Serialization.Encoder
  @spec encode(Graph.t(), keyword) :: {:ok, String.t()} | {:error, Exception.t()}
  def encode(%Graph{} = graph, opts \\ []) do
    TurtleTriG.Encoder.encode(graph, :turtle, opts)
  end
end
