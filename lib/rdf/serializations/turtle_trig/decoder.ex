defmodule RDF.TurtleTriG.Decoder do
  @moduledoc !"Shared functions for the Turtle and TriG decoders."

  import RDF.Serialization.ParseHelper, only: [error_description: 1]

  alias RDF.Serialization.ParseError
  alias RDF.TurtleTriG.Decoder.AST

  @base_iri_type [
    type: {:or, [:string, :atom, {:struct, RDF.IRI}, {:struct, URI}]},
    type_doc: "`t:RDF.IRI.coercible/0`"
  ]

  @options [
    base_iri:
      @base_iri_type ++
        [
          doc: """
          The base IRI relative IRIs are resolved against, when no base IRI is defined with
          a `@base` directive within the document. The default is `RDF.default_base_iri/0`.
          """
        ],
    base: @base_iri_type ++ [doc: "An alias for `:base_iri`."],
    bnode_gen: [
      type: {:or, [:atom, :map]},
      type_doc:
        "`:uuid` | `:random` | `:increment` | `t:module/0` | `t:RDF.BlankNode.Generator.Algorithm.t/0`",
      doc: """
      The generator of the identifiers for the blank nodes without a label. See above.
      """
    ]
  ]

  @doc """
  The options of the Turtle and TriG decoders as a `NimbleOptions` schema.
  """
  def options, do: @options

  @shared_doc """
  ## Blank Node Generation

  When interpreting blank node descriptions, the decoder generates blank node
  identifiers. By default, it uses `RDF.BlankNode.Generator.UUID` to create
  random identifiers, ensuring uniqueness across multiple parsing operations.
  This behavior prevents unintended merging of unrelated blank nodes,
  which could occur with deterministic identifiers, e.g. from
  `RDF.BlankNode.Generator.Increment`.

  You can customize blank node generation using the `bnode_gen` option and
  providing either a module implementing `RDF.BlankNode.Generator.Algorithm`
  or an instantiated `RDF.BlankNode.Generator.Algorithm` struct in case you
  want to customize the generator. See the respective
  `RDF.BlankNode.Generator.Algorithm` implementation on what fields can be set.
  You can also use `:uuid`, `:random` or `:increment` as short values for the
  respective `RDF.BlankNode.Generator.Algorithm` implementations.

  Example usage:

      RDF.Turtle.Decoder.decode!(turtle_string,
        bnode_gen: RDF.BlankNode.Generator.Increment.new(prefix: "x", counter: 42))

  To set a global or environment-specific default, use the `turtle_trig_decoder_bnode_gen`
  application config (e.g. the `RDF.BlankNode.Generator.Increment` implementation,
  generating deterministic blank nodes, can make testing easier):

      config :rdf,
        turtle_trig_decoder_bnode_gen: :increment

  ## Options

  #{NimbleOptions.docs(@options)}
  """

  def shared_doc, do: @shared_doc

  @doc """
  Decodes a Turtle or TriG document with the parser of the given `format`.
  """
  def decode(content, format, parser, opts) do
    with {:ok, tokens, _} <- tokenize(content),
         {:ok, ast} <- parse(tokens, parser),
         {:ok, data} <- AST.build(format.structure_type(), ast, base_iri(opts), opts) do
      {:ok, data}
    else
      {:error, {error_line, :turtle_trig_lexer, error_descriptor}, _error_line_again} ->
        {:error, parse_error(format, error_line, error_descriptor)}

      {:error, {error_line, ^parser, error_descriptor}} ->
        {:error, parse_error(format, error_line, error_descriptor)}

      {:error, %ParseError{} = error} ->
        {:error, %ParseError{error | format: format}}
    end
  end

  def tokenize(content), do: content |> to_charlist() |> :turtle_trig_lexer.string()

  def parse([], _parser), do: {:ok, []}
  def parse(tokens, parser), do: parser.parse(tokens)

  defp base_iri(opts) do
    base_iri =
      Keyword.get_lazy(
        opts,
        :base_iri,
        fn -> Keyword.get_lazy(opts, :base, fn -> RDF.default_base_iri() end) end
      )

    base_iri && RDF.iri(base_iri)
  end

  defp parse_error(format, line, error_descriptor) do
    %ParseError{format: format, line: line, description: error_description(error_descriptor)}
  end
end
