defmodule RDF.NQuads.Encoder do
  @options [
    sort: [
      type: :boolean,
      doc: """
      Whether the encoded statements are sorted into Unicode code point order.
      Since this needs all statements, the option is not available when writing to a
      stream, and a file is not written through a stream when it is set.
      The default is `false`.
      """
    ]
  ]

  @moduledoc """
  An encoder for N-Quads serializations of RDF.ex data structures.

  As for all encoders of `RDF.Serialization.Format`s, you normally won't use these
  functions directly, but via one of the `write_` functions on the `RDF.NQuads`
  format module or the generic `RDF.Serialization` module.

  The graph, the statements of an `RDF.Graph` or `RDF.Description` are written
  to, is set with the `:default_graph_name` option of the write functions.

  The encoder writes one statement after the other and gets by with an enumerable
  of statements (see `RDF.Serialization.Encoder`). So the statements of a list or
  stream are not collected in an `RDF.Dataset` first by the write functions, but
  written in their order and with their duplicates, those of a stream lazily.

  ## Options

  #{NimbleOptions.docs(@options)}
  """

  use RDF.Serialization.Encoder,
    input: :statements,
    streaming: :preferred,
    options: @options,
    non_streaming_options: [:sort]

  alias RDF.Statement

  @doc """
  Encodes the given statements in N-Quads format.

  A triple is a statement of the default graph.

  See the module documentation for the available options.
  """
  @impl RDF.Serialization.Encoder
  @spec encode(Enumerable.t(Statement.t()), keyword) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def encode(data, opts \\ []) do
    if Keyword.get(opts, :sort, false) do
      {:ok,
       data
       |> Enum.map(&statement/1)
       |> Enum.sort()
       |> Enum.join()}
    else
      {:ok,
       data
       |> Enum.map(&iolist_statement/1)
       |> IO.iodata_to_binary()}
    end
  end

  @doc """
  Encodes the given statements into a stream of N-Quads.

  The stream emits the statements as strings or as IO lists, depending on the
  `:mode` option the write functions pass on: `:string` (the default) or `:iodata`.
  """
  @impl RDF.Serialization.Encoder
  @spec stream(Enumerable.t(Statement.t()), keyword) :: Enumerable.t()
  def stream(data, opts \\ []) do
    case Keyword.get(opts, :mode, :string) do
      :string -> Stream.map(data, &statement/1)
      :iodata -> Stream.map(data, &iolist_statement/1)
      invalid -> raise "Invalid stream mode: #{invalid}"
    end
  end

  @doc """
  Encodes a statement as a line of N-Quads.

  A triple is a statement of the default graph.
  """
  @spec statement(Statement.t()) :: String.t()
  def statement(statement)

  def statement({subject, predicate, object, nil}) do
    "#{term(subject)} #{term(predicate)} #{term(object)} .\n"
  end

  def statement({subject, predicate, object, graph}) do
    "#{term(subject)} #{term(predicate)} #{term(object)} #{term(graph)} .\n"
  end

  def statement({subject, predicate, object}) do
    statement({subject, predicate, object, nil})
  end

  defdelegate term(value), to: RDF.NTriples.Encoder

  @spec iolist_statement(Statement.t()) :: iolist
  def iolist_statement(statement)

  def iolist_statement({subject, predicate, object, nil}) do
    [iolist_term(subject), " ", iolist_term(predicate), " ", iolist_term(object), " .\n"]
  end

  def iolist_statement({subject, predicate, object, graph}) do
    [
      iolist_term(subject),
      " ",
      iolist_term(predicate),
      " ",
      iolist_term(object),
      " ",
      iolist_term(graph),
      " .\n"
    ]
  end

  def iolist_statement({subject, predicate, object}) do
    iolist_statement({subject, predicate, object, nil})
  end

  defdelegate iolist_term(value), to: RDF.NTriples.Encoder
end
