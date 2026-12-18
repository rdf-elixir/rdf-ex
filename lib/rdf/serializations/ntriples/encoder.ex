defmodule RDF.NTriples.Encoder do
  @options [
    sort: [
      type: :boolean,
      doc: """
      Whether the encoded triples are sorted into Unicode code point order.
      Since this needs all triples, the option is not available when writing to a
      stream, and a file is not written through a stream when it is set.
      The default is `false`.
      """
    ]
  ]

  @moduledoc """
  An encoder for N-Triples serializations of RDF.ex data structures.

  As for all encoders of `RDF.Serialization.Format`s, you normally won't use these
  functions directly, but via one of the `write_` functions on the `RDF.NTriples`
  format module or the generic `RDF.Serialization` module.

  The encoder writes one triple after the other and gets by with an enumerable
  of triples (see `RDF.Serialization.Encoder`). So the triples of a list or
  stream are not collected in an `RDF.Graph` first by the write functions, but
  written in their order and with their duplicates, those of a stream lazily.

  ## Options

  #{NimbleOptions.docs(@options)}
  """

  use RDF.Serialization.Encoder,
    input: :statements,
    streaming: :preferred,
    options: @options,
    non_streaming_options: [:sort]

  alias RDF.{Triple, Term, IRI, BlankNode, Literal, LangString, XSD}

  @doc """
  Encodes the given triples in N-Triples format.

  See the module documentation for the available options.
  """
  @impl RDF.Serialization.Encoder
  @spec encode(Enumerable.t(Triple.t()), keyword) ::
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
  Encodes the given triples into a stream of N-Triples.

  The stream emits the statements as strings or as IO lists, depending on the
  `:mode` option the write functions pass on: `:string` (the default) or `:iodata`.
  """
  @impl RDF.Serialization.Encoder
  @spec stream(Enumerable.t(Triple.t()), keyword) :: Enumerable.t()
  def stream(data, opts \\ []) do
    case Keyword.get(opts, :mode, :string) do
      :string -> Stream.map(data, &statement(&1))
      :iodata -> Stream.map(data, &iolist_statement(&1))
      invalid -> raise "Invalid stream mode: #{invalid}"
    end
  end

  @spec statement(Triple.t()) :: String.t()
  def statement({subject, predicate, object}) do
    "#{term(subject)} #{term(predicate)} #{term(object)} .\n"
  end

  @spec term(Term.t()) :: String.t()
  def term(%IRI{} = iri) do
    "<#{to_string(iri)}>"
  end

  def term(%Literal{literal: %LangString{} = lang_string}) do
    ~s["#{escape_string(lang_string.value)}"@#{lang_string.language}]
  end

  def term(%Literal{literal: %XSD.String{} = xsd_string}) do
    ~s["#{escape_string(xsd_string.value)}"]
  end

  def term(%Literal{} = literal) do
    ~s["#{escape_string(Literal.lexical(literal))}"^^<#{to_string(Literal.datatype_id(literal))}>]
  end

  def term(%BlankNode{} = bnode) do
    to_string(bnode)
  end

  def term({s, p, o}) do
    "<< #{term(s)} #{term(p)} #{term(o)} >>"
  end

  @spec iolist_statement(Triple.t()) :: iolist
  def iolist_statement({subject, predicate, object}) do
    [iolist_term(subject), " ", iolist_term(predicate), " ", iolist_term(object), " .\n"]
  end

  @spec iolist_term(Term.t()) :: String.t()
  def iolist_term(%IRI{} = iri) do
    ["<", iri.value, ">"]
  end

  def iolist_term(%Literal{literal: %LangString{} = lang_string}) do
    [~S["], escape_string(lang_string.value), ~S["@], lang_string.language]
  end

  def iolist_term(%Literal{literal: %XSD.String{} = xsd_string}) do
    [~S["], escape_string(xsd_string.value), ~S["]]
  end

  def iolist_term(%Literal{} = literal) do
    [
      ~S["],
      escape_string(Literal.lexical(literal)),
      ~S["^^<],
      to_string(Literal.datatype_id(literal)),
      ">"
    ]
  end

  def iolist_term(%BlankNode{} = bnode) do
    to_string(bnode)
  end

  def iolist_term({s, p, o}) do
    ["<< ", iolist_term(s), " ", iolist_term(p), " ", iolist_term(o), " >>"]
  end

  @doc false
  def escape_string(string) do
    string
    |> String.replace("\\", "\\\\")
    |> String.replace("\t", "\\t")
    |> String.replace("\b", "\\b")
    |> String.replace("\n", "\\n")
    |> String.replace("\r", "\\r")
    |> String.replace("\f", "\\f")
    |> String.replace("\"", ~S[\"])
  end
end
