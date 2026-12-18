defmodule RDF.Turtle.Decoder do
  @moduledoc """
  A decoder for Turtle serializations to `RDF.Graph`s.

  As for all decoders of `RDF.Serialization.Format`s, you normally won't use these
  functions directly, but via one of the `read_` functions on the `RDF.Turtle` format
  module or the generic `RDF.Serialization` module.

  #{RDF.TurtleTriG.Decoder.shared_doc()}
  """

  use RDF.Serialization.Decoder, options: RDF.TurtleTriG.Decoder.options()

  alias RDF.Graph
  alias RDF.TurtleTriG

  @impl RDF.Serialization.Decoder
  @spec decode(String.t(), keyword) :: {:ok, Graph.t()} | {:error, Exception.t()}
  def decode(content, opts \\ []) do
    TurtleTriG.Decoder.decode(content, RDF.Turtle, :turtle_parser, opts)
  end

  def tokenize(content), do: TurtleTriG.Decoder.tokenize(content)

  def parse(tokens), do: TurtleTriG.Decoder.parse(tokens, :turtle_parser)
end
