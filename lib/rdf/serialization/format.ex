defmodule RDF.Serialization.Format do
  @use_options [
    name: [
      type: :atom,
      required: true,
      doc: "The name atom of the format in lowercase, e.g. `:turtle`."
    ],
    name_aliases: [
      type: {:list, :string},
      default: [],
      doc:
        "Further names the format is commonly known by, in lowercase, e.g. `[\"n-triples\", \"nt\"]`."
    ],
    label: [
      type: :string,
      doc: """
      The human-readable name of the format, e.g. `"N-Triples"`. It is used in
      error messages. The default is the name.
      """
    ],
    iri: [
      type: {:or, [:string, {:struct, RDF.IRI}, nil]},
      default: nil,
      doc:
        "An IRI of the format, e.g. from the [W3C formats vocabulary](https://www.w3.org/ns/formats/)."
    ],
    media_types: [
      type: {:list, :string},
      default: [],
      doc: """
      The media types of the format, the canonical one first, each as
      `type/subtype` in lowercase and without parameters.
      """
    ],
    extensions: [
      type: {:list, :string},
      default: [],
      doc:
        "The file extensions of the format in lowercase and without the dot, the usual one first."
    ],
    structure_type: [
      type: {:in, [:graph, :dataset]},
      type_doc: "`:graph` | `:dataset`",
      required: true,
      doc: """
      The structure the format serializes: the read functions return an
      `RDF.Graph` resp. an `RDF.Dataset`, and the data given to the write
      functions is converted to it before the encoder is called, unless the
      encoder just needs the statements (see `RDF.Serialization.Encoder`).
      """
    ],
    rdf_star_support: [
      type: :boolean,
      default: false,
      doc: "Whether the format can represent quoted triples."
    ],
    decoder: [
      type: :atom,
      doc: """
      The `RDF.Serialization.Decoder` module of the format. The default is the
      `Decoder` module under the format module. `nil` declares a format which
      can't be read.
      """
    ],
    encoder: [
      type: :atom,
      doc: """
      The `RDF.Serialization.Encoder` module of the format. The default is the
      `Encoder` module under the format module. `nil` declares a format which
      can't be written.
      """
    ]
  ]

  @moduledoc """
  A behaviour for RDF serialization formats.

  A serialization format is declared with the options of `use`:

      defmodule SomeFormat do
        use RDF.Serialization.Format,
          name: :some_format,
          label: "Some Format",
          iri: "http://example.com/some_format",
          media_types: ["application/some-format"],
          extensions: ["ext"],
          structure_type: :graph
      end

  This generates the functions of this behaviour: the metadata functions
  returning the declared values, and the read and write functions, which do
  the file handling, the validation of the options and the conversion of the
  given data, and delegate the actual work to the decoder and the encoder of
  the format. All generated functions can be overridden.

  The main work is the implementation of an `RDF.Serialization.Decoder` and an
  `RDF.Serialization.Encoder` for the format. By default, they are expected in
  the `Decoder` and `Encoder` modules under the format module, i.e. in the
  example above in `SomeFormat.Decoder` and `SomeFormat.Encoder`. Other modules
  are declared with the `:decoder` and `:encoder` options. A format for one
  direction only is declared with `decoder: nil` resp. `encoder: nil`.

  The format module can be compiled without its decoder and encoder: they are
  called at runtime only. A declared decoder or encoder whose module doesn't
  exist is therefore no compile error: it is reported with a warning after the
  compilation, and its use raises an `UndefinedFunctionError`.
  What a format is capable of can be asked with
  `c:read_support?/0`, `c:write_support?/0`, `c:read_stream_support?/0` and
  `c:write_stream_support?/0`. The read and write functions exist on every
  format and answer the use of a missing capability with an
  `RDF.Serialization.UnsupportedCapabilityError`.

  The functions of the format module work right away. For the generic
  functions of `RDF.Serialization` and `RDF`, which find a format by its name,
  media type or file extension, the format has to be made known with the
  `:additional_formats` configuration, see `RDF.Serialization`.

  ## Options

  #{NimbleOptions.docs(@use_options)}
  """

  alias RDF.{Dataset, Graph}
  alias RDF.Serialization.{Reader, Writer, Options}

  @use_options_schema NimbleOptions.new!(@use_options)

  @type structure_type :: :graph | :dataset

  @typedoc """
  The data the write functions accept: any `RDF.Data.Source` or an enumerable
  of statements, such as a list or a stream. It is converted to the
  `c:structure_type/0` of the format before the encoder is called, unless the
  encoder declares `input: :statements`.
  """
  @type write_data :: RDF.Data.Source.t() | Enumerable.t(RDF.Statement.t())

  @doc """
  The name atom of the serialization format, in lowercase.

  `RDF.Serialization.format/1` compares the name it is given in lowercase with
  this name and the `c:name_aliases/0` as they are. The options of `use` are
  checked for this form; an implementation by hand has to return it itself.
  """
  @callback name :: atom

  @doc """
  Further names the serialization format is commonly known by, in lowercase like the `c:name/0`.
  """
  @callback name_aliases :: [String.t()]

  @doc """
  The human-readable name of the serialization format.
  """
  @callback label :: String.t()

  @doc """
  An IRI of the serialization format.
  """
  @callback iri :: RDF.IRI.t() | nil

  @doc """
  The media types of the serialization format, the canonical one first.

  Each is a `type/subtype` in lowercase and without parameters, the form
  `RDF.Serialization.format_by_media_type/1` compares with, see `c:name/0`.
  """
  @callback media_types :: [String.t()]

  @doc """
  The canonical media type of the serialization format.
  """
  @callback media_type :: String.t() | nil

  @doc """
  The file extensions of the serialization format, the usual one first.

  Each is in lowercase and without the dot, the form
  `RDF.Serialization.format_by_extension/1` compares with, see `c:name/0`.
  """
  @callback extensions :: [String.t()]

  @doc """
  The usual file extension of the serialization format.
  """
  @callback extension :: String.t() | nil

  @doc """
  The structure the serialization format serializes.
  """
  @callback structure_type :: structure_type

  @doc """
  Whether the serialization format can represent quoted triples.
  """
  @callback rdf_star_support? :: boolean

  @doc """
  The `RDF.Serialization.Decoder` module for the serialization format or `nil`, if it can't be read.
  """
  @callback decoder :: module | nil

  @doc """
  The `RDF.Serialization.Encoder` module for the serialization format or `nil`, if it can't be written.
  """
  @callback encoder :: module | nil

  @doc """
  Whether the serialization format can be read.
  """
  @callback read_support? :: boolean

  @doc """
  Whether the serialization format can be written.
  """
  @callback write_support? :: boolean

  @doc """
  Whether the serialization format can be read from a stream.
  """
  @callback read_stream_support? :: boolean

  @doc """
  Whether the serialization format can be written to a stream.
  """
  @callback write_stream_support? :: boolean

  @callback read_string(String.t(), keyword) ::
              {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}
  @callback read_string!(String.t(), keyword) :: Graph.t() | Dataset.t()
  @callback read_stream(Enumerable.t(), keyword) ::
              {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}
  @callback read_stream!(Enumerable.t(), keyword) :: Graph.t() | Dataset.t()
  @callback read_file(Path.t(), keyword) ::
              {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}
  @callback read_file!(Path.t(), keyword) :: Graph.t() | Dataset.t()
  @callback write_string(write_data, keyword) :: {:ok, String.t()} | {:error, Exception.t()}
  @callback write_string!(write_data, keyword) :: String.t()
  @callback write_stream(write_data, keyword) :: Enumerable.t()
  @callback write_file(write_data, Path.t(), keyword) :: :ok | {:error, Exception.t()}
  @callback write_file!(write_data, Path.t(), keyword) :: :ok

  @doc false
  def __use_options__!(opts, module) do
    opts = Options.validate_use!(opts, @use_options_schema, __MODULE__, module)
    name = Keyword.fetch!(opts, :name)

    if is_nil(name) or is_boolean(name) do
      raise ArgumentError,
            "invalid options for `use #{inspect(__MODULE__)}` in #{inspect(module)}: " <>
              "invalid value for :name option: expected a name atom, got: #{inspect(name)}"
    end

    if not lowercase?(Atom.to_string(name)) do
      raise ArgumentError,
            "invalid options for `use #{inspect(__MODULE__)}` in #{inspect(module)}: " <>
              "invalid value for :name option: expected a name in lowercase, got: #{inspect(name)}"
    end

    check_list!(opts, :media_types, module)
    check_list!(opts, :extensions, module)
    check_list!(opts, :name_aliases, module)

    opts
    |> Keyword.put_new(:label, Atom.to_string(name))
    |> Keyword.update!(:iri, &(&1 && RDF.IRI.new(&1)))
    |> Keyword.put_new(:decoder, Module.concat(module, Decoder))
    |> Keyword.put_new(:encoder, Module.concat(module, Encoder))
  end

  defp check_list!(opts, key, module) do
    values = Keyword.fetch!(opts, key)

    cond do
      values != Enum.uniq(values) ->
        raise ArgumentError,
              "invalid options for `use #{inspect(__MODULE__)}` in #{inspect(module)}: " <>
                "the #{inspect(key)} option contains duplicates: #{inspect(values)}"

      key == :extensions and Enum.any?(values, &String.starts_with?(&1, ".")) ->
        raise ArgumentError,
              "invalid options for `use #{inspect(__MODULE__)}` in #{inspect(module)}: " <>
                "the :extensions are given without the dot, got: #{inspect(values)}"

      value = Enum.find(values, &(not normal_form?(key, &1))) ->
        raise ArgumentError,
              "invalid options for `use #{inspect(__MODULE__)}` in #{inspect(module)}: " <>
                "the #{inspect(key)} are given #{normal_form(key)}, got: #{inspect(value)}"

      true ->
        :ok
    end
  end

  # The lookups of `RDF.Serialization` normalize what they are given and compare it with the
  # declared values as they are, so a value which is not in this form would never be found.
  @media_type ~r/\A[a-z0-9!#$%&'*+.^_`|~-]+\/[a-z0-9!#$%&'*+.^_`|~-]+\z/

  defp normal_form?(:media_types, value), do: value =~ @media_type

  defp normal_form?(_key, value),
    do: value != "" and lowercase?(value) and value == String.trim(value)

  defp normal_form(:media_types), do: "as type/subtype in lowercase and without parameters"
  defp normal_form(_key), do: "in lowercase, non-empty and without whitespace around them"

  defp lowercase?(string), do: string == String.downcase(string, :ascii)

  # Whether the modules of the decoder and the encoder exist, can't be checked when the format
  # is compiled, which must be possible before them. So it is checked afterwards.
  @doc false
  def __after_verify__(format) do
    for {kind, codec, capability} <- [
          {"decoder", format.decoder(), "read"},
          {"encoder", format.encoder(), "written"}
        ],
        codec != nil and not Code.ensure_loaded?(codec) do
      IO.warn(
        "the #{kind} #{inspect(codec)} of the serialization format #{inspect(format)} " <>
          "is not available; a format which can't be #{capability} is declared with `#{kind}: nil`",
        []
      )
    end

    :ok
  end

  # The capability predicates ask the decoder/0 and encoder/0 functions of the format, so
  # that they hold for overridden ones, too.

  @doc false
  def codec_support?(nil), do: false
  def codec_support?(_codec), do: true

  @doc false
  def codec_stream_support?(nil), do: false
  def codec_stream_support?(codec), do: codec.stream_support?()

  @doc false
  def doc_ref(nil, direction) do
    "This format does not support #{direction}: the function answers with an `RDF.Serialization.UnsupportedCapabilityError`."
  end

  def doc_ref(codec, direction) do
    kind = if direction == "reading", do: "decoder", else: "encoder"

    """
    See the [module documentation of the #{kind}](`#{inspect(codec)}`) for the
    available format-specific options, all of which can be used in this
    function and will be passed through to the #{kind}.
    """
  end

  defmacro __using__(opts) do
    # credo:disable-for-next-line Credo.Check.Refactor.LongQuoteBlocks
    quote bind_quoted: [opts: opts, behaviour: __MODULE__] do
      opts = behaviour.__use_options__!(opts, __MODULE__)

      @behaviour behaviour
      @after_verify behaviour

      @impl behaviour
      def name, do: unquote(Keyword.fetch!(opts, :name))

      @impl behaviour
      def name_aliases, do: unquote(Keyword.fetch!(opts, :name_aliases))

      @impl behaviour
      def label, do: unquote(Keyword.fetch!(opts, :label))

      @impl behaviour
      def iri, do: unquote(Macro.escape(Keyword.fetch!(opts, :iri)))

      @impl behaviour
      def media_types, do: unquote(Keyword.fetch!(opts, :media_types))

      @impl behaviour
      def media_type, do: unquote(List.first(Keyword.fetch!(opts, :media_types)))

      @impl behaviour
      def extensions, do: unquote(Keyword.fetch!(opts, :extensions))

      @impl behaviour
      def extension, do: unquote(List.first(Keyword.fetch!(opts, :extensions)))

      @impl behaviour
      def structure_type, do: unquote(Keyword.fetch!(opts, :structure_type))

      @impl behaviour
      def rdf_star_support?, do: unquote(Keyword.fetch!(opts, :rdf_star_support))

      @impl behaviour
      def decoder, do: unquote(Keyword.fetch!(opts, :decoder))

      @impl behaviour
      def encoder, do: unquote(Keyword.fetch!(opts, :encoder))

      @impl behaviour
      def read_support?, do: unquote(behaviour).codec_support?(decoder())

      @impl behaviour
      def write_support?, do: unquote(behaviour).codec_support?(encoder())

      @impl behaviour
      def read_stream_support?, do: unquote(behaviour).codec_stream_support?(decoder())

      @impl behaviour
      def write_stream_support?, do: unquote(behaviour).codec_stream_support?(encoder())

      {structure, structure_type} =
        case Keyword.fetch!(opts, :structure_type) do
          :graph -> {"graph", quote(do: RDF.Graph.t())}
          :dataset -> {"dataset", quote(do: RDF.Dataset.t())}
        end

      decoder_doc_ref = behaviour.doc_ref(Keyword.fetch!(opts, :decoder), "reading")
      encoder_doc_ref = behaviour.doc_ref(Keyword.fetch!(opts, :encoder), "writing")

      @doc """
      Deserializes a #{structure} from a string.

      #{decoder_doc_ref}
      """
      @impl behaviour
      @spec read_string(String.t(), keyword) ::
              {:ok, unquote(structure_type)} | {:error, Exception.t()}
      def read_string(content, opts \\ []), do: Reader.read_string(__MODULE__, content, opts)

      @doc """
      Deserializes a #{structure} from a string.

      As opposed to `read_string/2`, it raises an exception if an error occurs.

      #{decoder_doc_ref}
      """
      @impl behaviour
      @spec read_string!(String.t(), keyword) :: unquote(structure_type)
      def read_string!(content, opts \\ []), do: Reader.read_string!(__MODULE__, content, opts)

      @doc """
      Deserializes a #{structure} from a stream.

      #{decoder_doc_ref}
      """
      @impl behaviour
      @spec read_stream(Enumerable.t(), keyword) ::
              {:ok, unquote(structure_type)} | {:error, Exception.t()}
      def read_stream(stream, opts \\ []), do: Reader.read_stream(__MODULE__, stream, opts)

      @doc """
      Deserializes a #{structure} from a stream.

      As opposed to `read_stream/2`, it raises an exception if an error occurs.

      #{decoder_doc_ref}
      """
      @impl behaviour
      @spec read_stream!(Enumerable.t(), keyword) :: unquote(structure_type)
      def read_stream!(stream, opts \\ []), do: Reader.read_stream!(__MODULE__, stream, opts)

      @doc """
      Deserializes a #{structure} from a file.

      ## Options

      #{Options.docs(:read_file)}

      #{decoder_doc_ref}
      """
      @impl behaviour
      @spec read_file(Path.t(), keyword) ::
              {:ok, unquote(structure_type)} | {:error, Exception.t()}
      def read_file(file, opts \\ []), do: Reader.read_file(__MODULE__, file, opts)

      @doc """
      Deserializes a #{structure} from a file.

      As opposed to `read_file/2`, it raises an exception if an error occurs.

      See `read_file/2` for the available format-independent options.

      #{decoder_doc_ref}
      """
      @impl behaviour
      @spec read_file!(Path.t(), keyword) :: unquote(structure_type)
      def read_file!(file, opts \\ []), do: Reader.read_file!(__MODULE__, file, opts)

      @doc """
      Serializes RDF data to a string.

      #{Options.data_doc()}

      ## Options

      #{Options.docs(:write_string)}

      #{encoder_doc_ref}
      """
      @impl behaviour
      @spec write_string(RDF.Serialization.Format.write_data(), keyword) ::
              {:ok, String.t()} | {:error, Exception.t()}
      def write_string(data, opts \\ []), do: Writer.write_string(__MODULE__, data, opts)

      @doc """
      Serializes RDF data to a string.

      As opposed to `write_string/2`, it raises an exception if an error occurs.

      See `write_string/2` for the available format-independent options.

      #{encoder_doc_ref}
      """
      @impl behaviour
      @spec write_string!(RDF.Serialization.Format.write_data(), keyword) :: String.t()
      def write_string!(data, opts \\ []), do: Writer.write_string!(__MODULE__, data, opts)

      @doc """
      Serializes RDF data to a stream.

      It raises an exception, if the format doesn't support streaming or the
      data can't be serialized.

      See `write_string/2` for the data which can be given.

      ## Options

      #{Options.docs(:write_stream)}

      #{encoder_doc_ref}
      """
      @impl behaviour
      @spec write_stream(RDF.Serialization.Format.write_data(), keyword) :: Enumerable.t()
      def write_stream(data, opts \\ []), do: Writer.write_stream(__MODULE__, data, opts)

      @doc """
      Serializes RDF data to a file.

      See `write_string/2` for the data which can be given.

      ## Options

      #{Options.docs(:write_file)}

      #{encoder_doc_ref}
      """
      @impl behaviour
      @spec write_file(RDF.Serialization.Format.write_data(), Path.t(), keyword) ::
              :ok | {:error, Exception.t()}
      def write_file(data, path, opts \\ []), do: Writer.write_file(__MODULE__, data, path, opts)

      @doc """
      Serializes RDF data to a file.

      As opposed to `write_file/3`, it raises an exception if an error occurs.

      See `write_file/3` for the available format-independent options.

      #{encoder_doc_ref}
      """
      @impl behaviour
      @spec write_file!(RDF.Serialization.Format.write_data(), Path.t(), keyword) :: :ok
      def write_file!(data, path, opts \\ []),
        do: Writer.write_file!(__MODULE__, data, path, opts)

      defoverridable behaviour

      # The behaviour has callbacks only for the full arities. Without the shorter ones of
      # the default arguments, an override with defaults would leave the generated clauses
      # in place, which then ignore the defaults of the override.
      defoverridable read_string: 1,
                     read_string!: 1,
                     read_stream: 1,
                     read_stream!: 1,
                     read_file: 1,
                     read_file!: 1,
                     write_string: 1,
                     write_string!: 1,
                     write_stream: 1,
                     write_file: 2,
                     write_file!: 2
    end
  end
end
