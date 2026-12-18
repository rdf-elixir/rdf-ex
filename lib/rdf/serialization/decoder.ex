defmodule RDF.Serialization.Decoder do
  @use_options [
    streaming: [
      type: {:in, [false, :supported, :preferred]},
      type_doc: "`false` | `:supported` | `:preferred`",
      default: false,
      doc: """
      Whether the decoder can decode from a stream, i.e. implements
      `c:decode_from_stream/2`. With `:preferred` files are read through a stream
      by default, with `:supported` only on request.
      """
    ],
    options: [
      type: {:or, [:keyword_list, nil]},
      default: nil,
      doc: """
      The options of the decoder as a `NimbleOptions` schema. With a schema, the
      options of the read functions of the format are validated against it and
      an unknown option is an error. Without one, all options are passed on to
      the decoder unchecked.

      The options are validated only: the decoder gets them as they are given.
      So a `:default` or a `:required` option in the schema is a compile error;
      apply a default where the option is read and document it in the `:doc` of
      the option. For the same reason the defaults in nested `:keys` and the
      conversions of `{:custom, _}` types have no effect.
      """
    ]
  ]

  @moduledoc """
  A behaviour for decoders of strings encoded in a specific `RDF.Serialization` format.

  A decoder is used through the read functions of its `RDF.Serialization.Format`
  and produces the structure this format declares with its
  `c:RDF.Serialization.Format.structure_type/0`.

      defmodule SomeFormat.Decoder do
        use RDF.Serialization.Decoder, streaming: :supported

        @impl true
        def decode(content, opts \\\\ []) do
          # ...
        end

        @impl true
        def decode_from_stream(stream, opts \\\\ []) do
          # ...
        end
      end

  Failures are returned as `{:error, exception}` tuples with an exception struct,
  an unparseable input in particular as an `RDF.Serialization.ParseError`.

  A decoder has to be defined with `use RDF.Serialization.Decoder`, not by
  implementing the callbacks of this behaviour by hand: the `use` also generates
  what the read functions need for the validation of the options.

  ## Options of `use`

  #{NimbleOptions.docs(@use_options)}

  The declaration of `:streaming` and the implementation of `c:decode_from_stream/2`
  must agree; a mismatch is a compile error. The bang variants `c:decode!/2` and
  `c:decode_from_stream!/2` are generated and can be overridden.
  """

  alias RDF.{Dataset, Graph}

  @use_options_schema NimbleOptions.new!(@use_options)

  @doc """
  Decodes a serialized `RDF.Graph` or `RDF.Dataset` from a string.

  It returns an `{:ok, data}` tuple, with `data` being the deserialized graph or
  dataset, or `{:error, exception}` if an error occurs.
  """
  @callback decode(String.t()) :: {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}

  @doc """
  Decodes a serialized `RDF.Graph` or `RDF.Dataset` from a string.

  It returns an `{:ok, data}` tuple, with `data` being the deserialized graph or
  dataset, or `{:error, exception}` if an error occurs.
  """
  @callback decode(String.t(), keyword) ::
              {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}

  @doc """
  Decodes a serialized `RDF.Graph` or `RDF.Dataset` from a string.

  As opposed to `decode/2`, it raises an exception if an error occurs.

  Note: The `__using__` macro automatically provides an overridable default
  implementation based on the non-bang `decode` function.
  """
  @callback decode!(String.t()) :: Graph.t() | Dataset.t()

  @doc """
  Decodes a serialized `RDF.Graph` or `RDF.Dataset` from a string.

  As opposed to `decode/2`, it raises an exception if an error occurs.

  Note: The `__using__` macro automatically provides an overridable default
  implementation based on the non-bang `decode` function.
  """
  @callback decode!(String.t(), keyword) :: Graph.t() | Dataset.t()

  @doc """
  Decodes a serialized `RDF.Graph` or `RDF.Dataset` from a stream.

  It returns an `{:ok, data}` tuple, with `data` being the deserialized graph or
  dataset, or `{:error, exception}` if an error occurs.

  It must be implemented, if and only if the decoder declares `:streaming`.
  """
  @callback decode_from_stream(Enumerable.t(), keyword) ::
              {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}

  @doc """
  Decodes a serialized `RDF.Graph` or `RDF.Dataset` from a stream.

  As opposed to `decode_from_stream/2`, it raises an exception if an error occurs.

  Note: The `__using__` macro automatically provides a default implementation
  based on the non-bang `decode_from_stream` function for decoders with streaming.
  """
  @callback decode_from_stream!(Enumerable.t(), keyword) :: Graph.t() | Dataset.t()

  @doc """
  The streaming declaration of the decoder: `false`, `:supported` or `:preferred`.
  """
  @callback streaming :: false | :supported | :preferred

  @doc """
  Whether the decoder can decode from a stream.
  """
  @callback stream_support? :: boolean

  @doc """
  The options of the decoder as a `NimbleOptions` schema or `nil`, if the decoder doesn't declare them.
  """
  @callback options :: keyword | nil

  @optional_callbacks decode_from_stream: 2, decode_from_stream!: 2

  @doc false
  def __use_options__!(opts, module) do
    RDF.Serialization.Options.validate_codec_use!(opts, @use_options_schema, __MODULE__, module)
  end

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts, behaviour: __MODULE__], generated: true do
      opts = behaviour.__use_options__!(opts, __MODULE__)

      @behaviour behaviour

      @rdf_serialization_streaming Keyword.fetch!(opts, :streaming)
      @rdf_serialization_options Keyword.fetch!(opts, :options)
      @rdf_serialization_options_schema @rdf_serialization_options &&
                                          NimbleOptions.new!(@rdf_serialization_options)

      @impl behaviour
      @spec decode!(String.t(), keyword) :: RDF.Graph.t() | RDF.Dataset.t()
      def decode!(content, opts \\ []) do
        case decode(content, opts) do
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
      def options, do: @rdf_serialization_options

      @doc false
      def __options__, do: @rdf_serialization_options_schema

      @before_compile behaviour
    end
  end

  defmacro __before_compile__(env) do
    streaming = Module.get_attribute(env.module, :rdf_serialization_streaming)

    RDF.Serialization.Options.check_streaming_declaration!(
      env,
      streaming,
      {:decode_from_stream, 2}
    )

    if streaming && not Module.defines?(env.module, {:decode_from_stream!, 2}, :def) do
      quote generated: true do
        @impl unquote(__MODULE__)
        def decode_from_stream!(stream, opts \\ []) do
          case decode_from_stream(stream, opts) do
            {:ok, data} -> data
            {:error, reason} -> raise reason
          end
        end
      end
    end
  end
end
