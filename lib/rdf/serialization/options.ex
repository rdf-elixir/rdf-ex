defmodule RDF.Serialization.Options do
  @moduledoc !"""
             The options of the `RDF.Serialization.Reader` and `RDF.Serialization.Writer`
             and the validation of the options of a read or write function.

             The options of such a function consist of the options of the reader or writer,
             defined here per function, and the options of the decoder or encoder, which a
             decoder or encoder declares with the `:options` of its `use`.
             """

  @stream [
    type: {:in, [true, false, :string, :iodata, nil]},
    type_doc: "`t:boolean/0` | `:string` | `:iodata`"
  ]

  @gzip [type: {:or, [:boolean, nil]}, type_doc: "`t:boolean/0`"]

  @file_mode [type: :any, type_doc: "list of `t:File.mode/0`"]

  @read_file [
    stream:
      @stream ++
        [
          doc: """
          Whether the file is read through a stream. A format which doesn't support
          streaming, answers a request for it with an error.
          The default is `true` for a format that prefers streaming (see
          `c:RDF.Serialization.Decoder.streaming/0`) and `false` otherwise.
          """
        ],
    gzip: @gzip ++ [doc: "Whether to read from a gzipped file. The default is `false`."],
    file_mode:
      @file_mode ++
        [
          doc: """
          The modes for opening the file. The default is `[:read, :utf8]`.
          """
        ]
  ]

  @write [
    on_named_graphs: [
      type: {:in, [:error, :merge]},
      type_doc: "`:error` | `:merge`",
      doc: """
      What to do with an `RDF.Dataset` with named graphs, when the format
      serializes graphs: return an `RDF.Serialization.NamedGraphsUnsupportedError`
      with `:error`, or serialize the union of all graphs with `:merge`.
      A dataset consisting only of a default graph is serialized in any case.
      The same holds for the quads in a list or stream of statements; those of
      a stream can only be checked while they are written, so the error can
      occur after a part of them has been written.
      The default is `:error`.
      """
    ],
    default_graph_name: [
      type: :any,
      type_doc: "`t:RDF.Statement.coercible_graph_name/0`",
      doc: """
      The graph the statements of an `RDF.Description` or `RDF.Graph` are written
      to, when the format serializes datasets. The default is the name of the
      graph, resp. the default graph for a description. Statements given as
      triples in a list or stream are written to this graph, too. The option
      has no effect on an `RDF.Dataset` and on quads.
      """
    ],
    rdf_star: [
      type: :boolean,
      doc: """
      Set this to `false`, when the data is known to contain no quoted triples.
      For a format without RDF-star support, this skips the check for them,
      which otherwise is answered with an `RDF.Serialization.RDFStarUnsupportedError`.
      The statements of a stream are checked while they are written.
      The default is the value of `RDF.star?/0`.
      """
    ]
  ]

  @write_stream @write ++
                  [
                    mode: [
                      type: {:in, [:string, :iodata]},
                      type_doc: "`:string` | `:iodata`",
                      doc: """
                      Whether the stream emits strings or IO lists. The default is `:string`.
                      """
                    ]
                  ]

  @write_file @write ++
                [
                  stream:
                    @stream ++
                      [
                        doc: """
                        Whether the file is written through a stream: `:string` or `:iodata`
                        for a stream of strings resp. IO lists, `true` for a stream, when the
                        kind doesn't matter, or `false`. A format which doesn't support
                        streaming, answers a request for it with an error.
                        The default is `:iodata` for a format that prefers streaming (see
                        `c:RDF.Serialization.Encoder.streaming/0`), unless an option is set
                        which needs the whole document, and `false` otherwise.
                        An error in the middle of a stream leaves an incomplete file behind,
                        with `:force` also in place of an existing one.
                        """
                      ],
                  gzip:
                    @gzip ++ [doc: "Whether to write to a gzipped file. The default is `false`."],
                  force: [
                    type: {:or, [:boolean, nil]},
                    type_doc: "`t:boolean/0`",
                    doc: """
                    Whether to overwrite an existing file. Without it, an existing file
                    is an error. The default is `false`.
                    """
                  ],
                  file_mode:
                    @file_mode ++
                      [
                        doc: """
                        The modes for opening the file. The default is `[:write, :exclusive]`.
                        """
                      ]
                ]

  @schemas %{
    read_string: [],
    read_stream: [],
    read_file: @read_file,
    write_string: @write,
    write_stream: @write_stream,
    write_file: @write_file
  }

  @compiled Map.new(@schemas, fn {function, schema} ->
              {function, {Keyword.keys(schema), NimbleOptions.new!(schema)}}
            end)

  @doc """
  Validates the options of the `use` of one of the serialization behaviours at compile time.
  """
  @spec validate_use!(keyword, NimbleOptions.t(), module, module) :: keyword
  def validate_use!(opts, schema, behaviour, module) do
    case NimbleOptions.validate(opts, schema) do
      {:ok, opts} ->
        opts

      {:error, error} ->
        raise ArgumentError,
              "invalid options for `use #{inspect(behaviour)}` in #{inspect(module)}: " <>
                Exception.message(error)
    end
  end

  @doc """
  Validates the options of the `use` of the decoder or the encoder behaviour at compile time.

  The options of a read or write function are validated against the schema of the
  `:options`, but given to the decoder resp. encoder as they are. A default or a
  required option in this schema would promise what doesn't happen, so both are rejected.
  """
  @spec validate_codec_use!(keyword, NimbleOptions.t(), module, module) :: keyword
  def validate_codec_use!(opts, schema, behaviour, module) do
    opts = validate_use!(opts, schema, behaviour, module)

    declared =
      for {key, spec} when is_list(spec) <- Keyword.fetch!(opts, :options) || [],
          Keyword.has_key?(spec, :default) or Keyword.get(spec, :required, false),
          do: key

    if declared != [] do
      raise ArgumentError,
            "invalid options for `use #{inspect(behaviour)}` in #{inspect(module)}: " <>
              "the schema of the :options declares a :default or :required for " <>
              "#{inspect(declared)}, which is not supported: the options are validated, " <>
              "but not completed; apply a default where the option is read and document it " <>
              "in the :doc of the option"
    end

    opts
  end

  @doc """
  Checks at compile time, that the streaming declaration of a decoder or encoder
  agrees with the presence of its stream function.
  """
  @spec check_streaming_declaration!(Macro.Env.t(), false | :supported | :preferred, {atom, 2}) ::
          :ok
  def check_streaming_declaration!(env, streaming, {name, arity} = function) do
    implemented? = Module.defines?(env.module, function, :def)

    cond do
      streaming && not implemented? ->
        raise CompileError,
          file: env.file,
          line: env.line,
          description:
            "#{inspect(env.module)} declares `streaming: #{inspect(streaming)}`, " <>
              "but does not implement #{name}/#{arity}"

      implemented? && !streaming ->
        raise CompileError,
          file: env.file,
          line: env.line,
          description:
            "#{inspect(env.module)} implements #{name}/#{arity}, but does not declare it: " <>
              "use the option `streaming: :supported` or `streaming: :preferred`"

      true ->
        :ok
    end
  end

  @type function_kind ::
          :read_string | :read_stream | :read_file | :write_string | :write_stream | :write_file

  @doc !"The documentation of the data the write functions accept."
  @spec data_doc :: String.t()
  def data_doc do
    """
    The data can be any `RDF.Data.Source`, or a list or stream of statements with
    RDF terms, as `RDF.triple/3` and `RDF.quad/4` create them. An encoder which
    works on a graph or dataset gets one built of the data. An encoder which
    writes statement by statement, like those of N-Triples and N-Quads, gets the
    statements without this step: those of a list or stream are written in their
    order and with their duplicates, those of a stream lazily.
    """
  end

  @doc """
  The documentation of the reader resp. writer options of a function.
  """
  @spec docs(function_kind) :: String.t()
  def docs(function), do: @schemas |> Map.fetch!(function) |> NimbleOptions.docs()

  @doc """
  Validates the options of a read or write function and splits them into the
  options of the reader resp. writer and the options of the decoder resp. encoder.

  An invalid value raises everywhere, and so does an option which is given more
  than once: which of its values counts, would depend on how the option is read.
  An unknown option raises, when the given `codec` declares its options, since no
  one would read it. The options for a codec without declared options are passed
  on to it unchecked.
  """
  @spec validate!(keyword, function_kind, module) :: {keyword, keyword}
  def validate!([], _function, _codec), do: {[], []}

  def validate!(opts, function, codec) do
    {keys, schema} = Map.fetch!(@compiled, function)
    {generic_opts, codec_opts} = Keyword.split(opts, keys)
    codec_schema = if codec_opts != [], do: codec.__options__()

    with :ok <- validate(generic_opts, schema),
         :ok <- validate(codec_opts, codec_schema) do
      {generic_opts, codec_opts}
    else
      {:error, error} -> invalid!(error, opts, function, codec)
    end
  end

  defp validate([], _schema), do: :ok
  defp validate(_opts, nil), do: :ok

  defp validate(opts, schema) do
    with {:ok, _} <- NimbleOptions.validate(opts, schema), do: :ok
  end

  # The error of a failed validation is not raised as it is: an unknown option is only
  # reported with the options of the schema it was validated against, and an option which
  # is given twice as an unknown one. So the options are validated once more, every option
  # once and against the options of the function and of the codec together.
  @spec invalid!(Exception.t(), keyword, function_kind, module) :: no_return
  defp invalid!(error, opts, function, codec) do
    schema = Map.fetch!(@schemas, function)

    {opts, schema} =
      case codec.options() do
        nil -> {Keyword.take(opts, Keyword.keys(schema)), schema}
        codec_schema -> {opts, schema ++ Keyword.drop(codec_schema, Keyword.keys(schema))}
      end

    opts |> Enum.uniq_by(fn {key, _} -> key end) |> NimbleOptions.validate!(schema)
    check_duplicates!(opts)

    raise error
  end

  @doc """
  Raises the error for the options which are given more than once in the given options.
  """
  @spec check_duplicates!(keyword) :: :ok
  def check_duplicates!([]), do: :ok
  def check_duplicates!([_]), do: :ok

  def check_duplicates!(opts) do
    keys = Keyword.keys(opts)

    case Enum.uniq(keys -- Enum.uniq(keys)) do
      [] ->
        :ok

      duplicates ->
        raise NimbleOptions.ValidationError,
          key: duplicates,
          message:
            "duplicate options #{inspect(duplicates)}: an option must be given only once; " <>
              "set an option of a keyword list with Keyword.put/3 or Keyword.put_new/3"
    end
  end

  @doc """
  Removes the options, the given `function` on a format with the given `codec` doesn't know.

  This is what makes a format-specific option usable with the functions on
  `RDF.Serialization`, where the format is only known at runtime.
  When the codec doesn't declare its options or declares them for any key,
  all options are kept.
  """
  @spec applicable(keyword, function_kind, module | nil) :: keyword
  def applicable([], _function, _codec), do: []
  def applicable(opts, _function, nil), do: opts

  def applicable(opts, function, codec) do
    codec_schema = codec.options()

    # a schema with the `:*` key of NimbleOptions knows every option
    if is_nil(codec_schema) or Keyword.has_key?(codec_schema, :*) do
      opts
    else
      {keys, _} = Map.fetch!(@compiled, function)
      Enum.filter(opts, fn {key, _} -> key in keys or Keyword.has_key?(codec_schema, key) end)
    end
  end
end
