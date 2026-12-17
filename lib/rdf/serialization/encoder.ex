defmodule RDF.Serialization.Encoder do
  @use_options [
    streaming: [
      type: {:in, [false, :supported, :preferred]},
      type_doc: "`false` | `:supported` | `:preferred`",
      default: false,
      doc: """
      Whether the encoder can encode into a stream, i.e. implements `c:stream/2`.
      With `:preferred` files are written through a stream by default, with
      `:supported` only on request.
      """
    ],
    input: [
      type: {:in, [:structure, :statements]},
      type_doc: "`:structure` | `:statements`",
      default: :structure,
      doc: """
      What the encoder needs of the data. With `:structure` it gets the structure
      of its format, an `RDF.Graph` or an `RDF.Dataset`, to which the write
      functions convert all other data. An encoder which does nothing but
      enumerate the statements declares `:statements`: it gets an enumerable of
      the statements, and other `RDF.Data.Source`s, lists and streams are no
      longer converted, but passed on as such an enumerable.
      """
    ],
    options: [
      type: {:or, [:keyword_list, nil]},
      default: nil,
      doc: """
      The options of the encoder as a `NimbleOptions` schema. With a schema, the
      options of the write functions of the format are validated against it and
      an unknown option is an error. Without one, all options are passed on to
      the encoder unchecked.

      The options are validated only: the encoder gets them as they are given.
      So a `:default` or a `:required` option in the schema is a compile error;
      apply a default where the option is read and document it in the `:doc` of
      the option. For the same reason the defaults in nested `:keys` and the
      conversions of `{:custom, _}` types have no effect.
      """
    ],
    non_streaming_options: [
      type: {:list, :atom},
      default: [],
      doc: """
      The options which need the whole document and are therefore available on
      `c:encode/2` only, like sorting. When one of them is set, files are not
      written through a stream by default, and an explicit request for a stream
      is answered with an `RDF.Serialization.UnsupportedCapabilityError`.
      """
    ]
  ]

  @moduledoc """
  A behaviour for encoders of RDF data structures in a specific `RDF.Serialization` format.

  An encoder is used through the write functions of its `RDF.Serialization.Format`,
  which convert the given data to the structure this format declares with its
  `c:RDF.Serialization.Format.structure_type/0`. So, an encoder gets an `RDF.Graph`
  or an `RDF.Dataset` only, never an `RDF.Description` or another `RDF.Data.Source`,
  unless it declares that it just needs the statements (see below).

      defmodule SomeFormat.Encoder do
        use RDF.Serialization.Encoder

        @impl true
        def encode(graph, opts \\\\ []) do
          # ...
        end
      end

  An encoder has to be defined with `use RDF.Serialization.Encoder`, not by
  implementing the callbacks of this behaviour by hand: the `use` also generates
  what the write functions need for the validation of the options.

  ## Options of `use`

  #{NimbleOptions.docs(@use_options)}

  The declaration of `:streaming` and the implementation of `c:stream/2` must
  agree; a mismatch is a compile error. The bang variant `c:encode!/2` is
  generated and can be overridden.

  ## Errors

  Data which can't be encoded is an `RDF.Serialization.EncodeError`: `c:encode/2`
  returns it in an error tuple, `c:stream/2` raises it, since a stream has no other
  way to report an error. The `write_file/3` function of the format returns it in
  both cases. Any other exception of the encoder in a stream is taken for a bug and
  raised by `write_file/3`, too.

  An error which is known before the first element of the stream should be raised
  by `c:stream/2` itself. The file is opened after this call only, so it is neither
  created nor overwritten then, while an error in the middle of the stream leaves
  an incomplete file behind.

  Named graphs and quoted triples in the data for a format which doesn't support
  them are handled by the write functions, before the encoder gets the data.

  ## Encoders of statements

  An encoder which writes one statement after the other doesn't need a graph or
  dataset. With `input: :statements` it gets an enumerable of the statements
  instead, which it must only enumerate, and that once:

  - for a graph format an enumerable of triples
  - for a dataset format an enumerable of triples and quads, where a triple and a
    quad with the graph name `nil` are statements of the default graph; an
    `RDF.Dataset` enumerates its default graph as such quads

  This can be an `RDF.Graph` or `RDF.Dataset`, a list or a stream. The write
  functions still apply what is the same for all formats, like the
  `:on_named_graphs` and `:default_graph_name` options, but no longer by building
  a graph or dataset first: the statements of a list or stream are passed on in
  their order and with their duplicates, and a stream stays lazy, since what
  applies to its statements is applied while the encoder enumerates them.

      defmodule SomeFormat.Encoder do
        use RDF.Serialization.Encoder, input: :statements, streaming: :preferred

        @impl true
        def encode(statements, opts \\\\ []) do
          {:ok, Enum.map_join(statements, &line/1)}
        end

        @impl true
        def stream(statements, opts \\\\ []) do
          Stream.map(statements, &line/1)
        end
      end
  """

  alias RDF.{Dataset, Graph}

  @typedoc """
  The data an encoder is called with, depending on its `:input` declaration.
  """
  @type input :: Graph.t() | Dataset.t() | Enumerable.t(RDF.Statement.t())

  @use_options_schema NimbleOptions.new!(@use_options)

  @doc """
  Serializes an RDF data structure into a string.

  It should return an `{:ok, string}` tuple, with `string` being the serialized
  RDF data structure, or `{:error, exception}` if an error occurs.
  """
  @callback encode(input) :: {:ok, String.t()} | {:error, Exception.t()}

  @doc """
  Serializes an RDF data structure into a string.

  It should return an `{:ok, string}` tuple, with `string` being the serialized
  RDF data structure, or `{:error, exception}` if an error occurs.
  """
  @callback encode(input, keyword) :: {:ok, String.t()} | {:error, Exception.t()}

  @doc """
  Serializes an RDF data structure into a string.

  As opposed to `encode`, it raises an exception if an error occurs.

  Note: The `__using__` macro automatically provides an overridable default
  implementation based on the non-bang `encode` function.
  """
  @callback encode!(input) :: String.t()

  @doc """
  Serializes an RDF data structure into a string.

  As opposed to `encode`, it raises an exception if an error occurs.

  Note: The `__using__` macro automatically provides an overridable default
  implementation based on the non-bang `encode` function.
  """
  @callback encode!(input, keyword) :: String.t()

  @doc """
  Serializes an RDF data structure into a stream.

  It should return a stream emitting either strings or iodata of the
  serialized RDF data structure. If both forms are supported the form
  should be configurable via the `:mode` option and its values `:string`
  respective `:iodata`, which the write functions pass on to the encoder.

  Data which can't be encoded raises an `RDF.Serialization.EncodeError`, before
  the stream is returned, if possible.

  It must be implemented, if and only if the encoder declares `:streaming`.
  """
  @callback stream(input, keyword) :: Enumerable.t()

  @doc """
  The streaming declaration of the encoder: `false`, `:supported` or `:preferred`.
  """
  @callback streaming :: false | :supported | :preferred

  @doc """
  Whether the encoder can encode into a stream.
  """
  @callback stream_support? :: boolean

  @doc """
  What the encoder needs of the data: the `:structure` of its format or just the `:statements`.
  """
  @callback input :: :structure | :statements

  @doc """
  The options of the encoder as a `NimbleOptions` schema or `nil`, if the encoder doesn't declare them.
  """
  @callback options :: keyword | nil

  @doc """
  The options which need the whole document and are not available on `c:stream/2`.
  """
  @callback non_streaming_options :: [atom]

  @optional_callbacks stream: 2

  @doc false
  def __use_options__!(opts, module) do
    RDF.Serialization.Options.validate_codec_use!(opts, @use_options_schema, __MODULE__, module)
  end

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts, behaviour: __MODULE__], generated: true do
      opts = behaviour.__use_options__!(opts, __MODULE__)

      @behaviour behaviour

      @rdf_serialization_streaming Keyword.fetch!(opts, :streaming)
      @rdf_serialization_input Keyword.fetch!(opts, :input)
      @rdf_serialization_options Keyword.fetch!(opts, :options)
      @rdf_serialization_options_schema @rdf_serialization_options &&
                                          NimbleOptions.new!(@rdf_serialization_options)
      @rdf_serialization_non_streaming_options Keyword.fetch!(opts, :non_streaming_options)

      @impl behaviour
      @dialyzer {:nowarn_function, encode!: 2}
      @spec encode!(RDF.Serialization.Encoder.input(), keyword) :: String.t()
      def encode!(data, opts \\ []) do
        case encode(data, opts) do
          {:ok, data} -> data
          {:error, reason} -> raise reason
        end
      end

      defoverridable behaviour

      @impl behaviour
      def streaming, do: @rdf_serialization_streaming

      @impl behaviour
      def stream_support?, do: @rdf_serialization_streaming != false

      @impl behaviour
      def input, do: @rdf_serialization_input

      @impl behaviour
      def options, do: @rdf_serialization_options

      @impl behaviour
      def non_streaming_options, do: @rdf_serialization_non_streaming_options

      @doc false
      def __options__, do: @rdf_serialization_options_schema

      @before_compile behaviour
    end
  end

  defmacro __before_compile__(env) do
    RDF.Serialization.Options.check_streaming_declaration!(
      env,
      Module.get_attribute(env.module, :rdf_serialization_streaming),
      {:stream, 2}
    )

    nil
  end
end
