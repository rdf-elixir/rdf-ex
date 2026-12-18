defmodule RDF.TriG.Encoder do
  alias RDF.TurtleTriG

  @moduledoc """
  An encoder for TriG serializations of RDF.ex data structures.

  As for all encoders of `RDF.Serialization.Format`s, you normally won't use these
  functions directly, but via one of the `write_` functions on the `RDF.TriG`
  format module or the generic `RDF.Serialization` module.

  The graph, the statements of an `RDF.Graph` or `RDF.Description` are written
  to, is set with the `:default_graph_name` option of the write functions.

  ## Options

  #{NimbleOptions.docs(TurtleTriG.Encoder.options(:trig))}
  """

  use RDF.Serialization.Encoder, options: TurtleTriG.Encoder.options(:trig)

  alias RDF.Dataset

  @impl RDF.Serialization.Encoder
  @spec encode(Dataset.t(), keyword) :: {:ok, String.t()} | {:error, Exception.t()}
  def encode(%Dataset{} = dataset, opts \\ []) do
    TurtleTriG.Encoder.encode(dataset, :trig, opts)
  end
end
