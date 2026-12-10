defmodule RDF.TriG.Decoder do
  @moduledoc """
  A decoder for TriG serializations to `RDF.Dataset`s.

  As for all decoders of `RDF.Serialization.Format`s, you normally won't use these
  functions directly, but via one of the `read_` functions on the `RDF.TriG` format
  module or the generic `RDF.Serialization` module.

  #{RDF.TurtleTriG.Decoder.shared_doc()}
  """

  use RDF.Serialization.Decoder, options: RDF.TurtleTriG.Decoder.options()

  alias RDF.Dataset
  alias RDF.TurtleTriG

  @impl RDF.Serialization.Decoder
  @spec decode(String.t(), keyword) :: {:ok, Dataset.t()} | {:error, Exception.t()}
  def decode(content, opts \\ []) do
    TurtleTriG.Decoder.decode(content, RDF.TriG, :trig_parser, opts)
  end

  def tokenize(content), do: TurtleTriG.Decoder.tokenize(content)

  def parse(tokens), do: TurtleTriG.Decoder.parse(tokens, :trig_parser)
end
