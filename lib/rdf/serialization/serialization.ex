defmodule RDF.Serialization do
  @filters [
    structure_type: [
      type: {:in, [:graph, :dataset]},
      type_doc: "`:graph` | `:dataset`",
      doc: "The structure the format serializes."
    ],
    read: [type: :boolean, doc: "Whether the format can be read."],
    write: [type: :boolean, doc: "Whether the format can be written."],
    read_stream: [type: :boolean, doc: "Whether the format can be read from a stream."],
    write_stream: [type: :boolean, doc: "Whether the format can be written to a stream."],
    rdf_star: [type: :boolean, doc: "Whether the format can represent quoted triples."]
  ]

  @moduledoc """
  Functions for working with RDF serializations generically.

  Besides the registry of the serialization formats, this module includes the
  full serialization reader and writer API from the serialization format
  modules. As opposed to calling the reader and writer functions statically on
  the serialization format module, they can be used more dynamically on this
  module, where the format is determined at runtime.

  ## The format of the read and write functions

  The format is taken from the first of these which is given:

  1. the `:format` option with a name of the format (see `format/1`)
  2. the `:media_type` option with a media type of the format (see
     `format_by_media_type/1`)
  3. the extension of the file name, on the functions which read and write
     files (see `format_by_extension/1`)

  An option which is given has to resolve: a `:format` or `:media_type` no
  available format is known by is an `RDF.Serialization.UnknownFormatError`,
  also when the file name would tell the format. `nil` counts as not given.

  ## The registry

  The formats of RDF.ex and of the other packages of its ecosystem are known
  to this module, see `declared_formats/0`. A format of another package is
  available when this package is a dependency of the application, see
  `formats/1`.

  Further formats are made known with the `:additional_formats` configuration:

      config :rdf, additional_formats: [MyApp.MyFormat]

  This is a compile-time configuration of the application which uses RDF.ex;
  the configuration of a library is not loaded.

  The configured modules are not checked: one which can't be loaded is not
  available, like a format of a package which is not installed. That is also
  the case while the application is compiled, as long as the module of the
  format is not compiled yet: a module which reads a file in the format at
  compile time, e.g. a vocabulary namespace defined from such a file, has to
  call `Code.ensure_compiled!/1` with the format module before.

  ## Lookups

  A format is found by one of its names (`format/1`), media types
  (`format_by_media_type/1`), file extensions (`format_by_extension/1`) or by
  its IRI (`format_by_iri/1`), under these rules:

  - names, media types and extensions are compared without regard to case
  - the name, the canonical media type and the first extension of a format
    win over a name alias, a further media type and a further extension of
    another format
  - among formats of the same rank the one declared first wins: the formats of
    RDF.ex are declared before the ones of other packages and these before
    the `:additional_formats`
  """

  alias RDF.{Dataset, Graph}
  alias RDF.Serialization.{Format, Options, UnknownFormatError}

  @type format :: module

  @filters_schema NimbleOptions.new!(@filters)

  @builtin_formats [
    RDF.Turtle,
    RDF.TriG,
    RDF.NTriples,
    RDF.NQuads
  ]

  @ecosystem_formats [
    JSON.LD,
    RDF.XML
  ]

  @additional_formats Application.compile_env(:rdf, :additional_formats, [])

  unless is_list(@additional_formats) and Enum.all?(@additional_formats, &is_atom/1) do
    raise ArgumentError,
          "invalid :additional_formats configuration of :rdf: expected a list of " <>
            "serialization format modules, got: #{inspect(@additional_formats)}"
  end

  # The order is the order of the lookups. With the formats of RDF.ex first, the lookup of
  # one of them by its name, canonical media type or first extension doesn't have to ask
  # for a module of a package which is not installed, which is expensive: the code server
  # searches the whole code path for it, on every lookup.
  @formats Enum.uniq(@builtin_formats ++ @ecosystem_formats ++ @additional_formats)

  @doc """
  The list of all `RDF.Serialization.Format`s known to RDF.ex.

  These are the names of the format modules, not necessarily modules which can
  be called: a format of another package is only available when the package is
  a dependency of the application. Use `formats/1` for the available formats.

  ## Examples

      iex> RDF.Serialization.declared_formats() |> Enum.take(6)
      [RDF.Turtle, RDF.TriG, RDF.NTriples, RDF.NQuads, JSON.LD, RDF.XML]

  """
  @spec declared_formats :: [module]
  def declared_formats, do: @formats

  @doc """
  Alias for `formats/1`.
  """
  @spec available_formats(keyword) :: [format]
  def available_formats(filters \\ []), do: formats(filters)

  @doc """
  The list of all available `RDF.Serialization.Format`s in an application.

  A format which is known to RDF.ex is not available in an application, when
  it is implemented in another package which is not a dependency of the
  application. See `declared_formats/0` for all known formats.

  With filters, only the available formats with the given properties are
  returned.

  ## Filters

  #{NimbleOptions.docs(@filters)}

  ## Examples

      iex> RDF.Turtle in RDF.Serialization.formats()
      true
      iex> RDF.Serialization.formats(rdf_star: true)
      [RDF.Turtle, RDF.TriG, RDF.NTriples, RDF.NQuads]
      iex> RDF.Serialization.formats(structure_type: :graph, read_stream: true, rdf_star: true)
      [RDF.NTriples]

  """
  @spec formats(keyword) :: [format]
  def formats(filters \\ [])

  def formats([]), do: Enum.filter(@formats, &Code.ensure_loaded?/1)

  def formats(filters) when is_list(filters) do
    Options.check_duplicates!(filters)
    filters = NimbleOptions.validate!(filters, @filters_schema)

    Enum.filter(@formats, fn format ->
      Code.ensure_loaded?(format) and
        Enum.all?(filters, fn {filter, value} -> property(format, filter) == value end)
    end)
  end

  defp property(format, :structure_type), do: format.structure_type()
  defp property(format, :read), do: format.read_support?()
  defp property(format, :write), do: format.write_support?()
  defp property(format, :read_stream), do: format.read_stream_support?()
  defp property(format, :write_stream), do: format.write_stream_support?()
  defp property(format, :rdf_star), do: format.rdf_star_support?()

  @doc """
  The media types of all available formats.

  For every format its canonical media type comes first. The list includes the
  further media types the formats are recognized by, so it is not the list for
  an `Accept` header; use `c:RDF.Serialization.Format.media_type/0` of the
  `formats/1` for the canonical ones.

  ## Examples

      iex> RDF.Serialization.media_types() |> Enum.take(4)
      ["text/turtle", "application/x-turtle", "application/trig", "application/x-trig"]

  """
  @spec media_types :: [String.t()]
  def media_types, do: formats() |> Enum.flat_map(& &1.media_types()) |> Enum.uniq()

  @doc """
  The file extensions of all available formats.

  ## Examples

      iex> RDF.Serialization.extensions() |> Enum.take(4)
      ["ttl", "trig", "nt", "nq"]

  """
  @spec extensions :: [String.t()]
  def extensions, do: formats() |> Enum.flat_map(& &1.extensions()) |> Enum.uniq()

  @doc """
  Returns the `RDF.Serialization.Format` with the given name, if available.

  The name can be given as an atom or a string and is compared without regard
  to case with the names and the name aliases of the formats.

  ## Examples

      iex> RDF.Serialization.format(:turtle)
      RDF.Turtle
      iex> RDF.Serialization.format("turtle")
      RDF.Turtle
      iex> RDF.Serialization.format("N-Triples")
      RDF.NTriples
      iex> RDF.Serialization.format(:ttl)
      RDF.Turtle
      iex> RDF.Serialization.format(:jsonld)
      nil  # unless json_ld is defined as a dependency of the application
  """
  @spec format(String.t() | atom) :: format | nil
  def format(name)
  def format(nil), do: nil
  def format(name) when is_atom(name), do: by_name(@formats, name, nil, nil)
  def format(name) when is_binary(name), do: by_name(@formats, nil, downcase(name), nil)
  def format(_), do: nil

  # A format which is asked for with its name atom is found without a string being built.
  # The key for the comparison with the other names and with the aliases is built at the
  # first format which is not the one asked for. No atom is created from a string: the
  # atom of a format name need not exist yet, as long as the format module isn't loaded.
  defp by_name([format | formats], atom, key, alias_match) do
    if Code.ensure_loaded?(format) do
      name = format.name()

      if name == atom do
        format
      else
        key = key || atom |> Atom.to_string() |> downcase()

        cond do
          Atom.to_string(name) == key ->
            format

          is_nil(alias_match) and key in format.name_aliases() ->
            by_name(formats, atom, key, format)

          true ->
            by_name(formats, atom, key, alias_match)
        end
      end
    else
      by_name(formats, atom, key, alias_match)
    end
  end

  defp by_name([], _atom, _key, alias_match), do: alias_match

  @doc """
  Returns the `RDF.Serialization.Format` with the given name, if available.

  As opposed to `format/1`, it raises an `RDF.Serialization.UnknownFormatError`
  if no available format has the name.
  """
  @spec format!(String.t() | atom) :: format
  def format!(name), do: format(name) || raise(UnknownFormatError, name: name)

  @doc """
  Returns the `RDF.Serialization.Format` with the given media type, if available.

  The parameters of the media type are ignored, and it is compared without
  regard to case with all media types of the formats.

  ## Examples

      iex> RDF.Serialization.format_by_media_type("text/turtle")
      RDF.Turtle
      iex> RDF.Serialization.format_by_media_type("text/turtle; charset=utf-8")
      RDF.Turtle
      iex> RDF.Serialization.format_by_media_type("application/x-turtle")
      RDF.Turtle
      iex> RDF.Serialization.format_by_media_type("application/ld+json")
      nil  # unless json_ld is defined as a dependency of the application
  """
  @spec format_by_media_type(String.t()) :: format | nil
  def format_by_media_type(media_type)

  def format_by_media_type(media_type) when is_binary(media_type) do
    by_value(@formats, :media_type, :media_types, essence(media_type), nil)
  end

  def format_by_media_type(_), do: nil

  @doc """
  Returns the `RDF.Serialization.Format` with the given media type, if available.

  As opposed to `format_by_media_type/1`, it raises an
  `RDF.Serialization.UnknownFormatError` if no available format has the media type.
  """
  @spec format_by_media_type!(String.t()) :: format
  def format_by_media_type!(media_type) do
    format_by_media_type(media_type) || raise(UnknownFormatError, media_type: media_type)
  end

  @doc """
  Returns the `RDF.Serialization.Format` for the given file extension, if available.

  The extension can be given with or without the dot and is compared without
  regard to case with all extensions of the formats.

  ## Examples

      iex> RDF.Serialization.format_by_extension("ttl")
      RDF.Turtle
      iex> RDF.Serialization.format_by_extension(".TTL")
      RDF.Turtle
      iex> RDF.Serialization.format_by_extension("jsonld")
      nil  # unless json_ld is defined as a dependency of the application
  """
  @spec format_by_extension(String.t()) :: format | nil
  def format_by_extension(extension)

  def format_by_extension("." <> extension), do: format_by_extension(extension)
  def format_by_extension(""), do: nil

  def format_by_extension(extension) when is_binary(extension) do
    by_value(@formats, :extension, :extensions, downcase(extension), nil)
  end

  def format_by_extension(_), do: nil

  @doc """
  Returns the `RDF.Serialization.Format` for the given file extension, if available.

  As opposed to `format_by_extension/1`, it raises an
  `RDF.Serialization.UnknownFormatError` if no available format has the extension.
  """
  @spec format_by_extension!(String.t()) :: format
  def format_by_extension!(extension) do
    format_by_extension(extension) || raise(UnknownFormatError, extension: extension)
  end

  # The value a format is known by first (`primary`) wins over a further value of a format
  # declared before it (`all`), so a format declared before the one found has to be
  # remembered and all remaining formats have to be looked at, when it matches by a
  # further value only.
  defp by_value([format | formats], primary, all, key, further_match) do
    if Code.ensure_loaded?(format) do
      cond do
        apply(format, primary, []) == key ->
          format

        is_nil(further_match) and key in apply(format, all, []) ->
          by_value(formats, primary, all, key, format)

        true ->
          by_value(formats, primary, all, key, further_match)
      end
    else
      by_value(formats, primary, all, key, further_match)
    end
  end

  defp by_value([], _primary, _all, _key, further_match), do: further_match

  @doc """
  Returns the `RDF.Serialization.Format` with the given IRI, if available.

  The IRI can be given as everything `RDF.IRI.new/1` accepts.

  ## Examples

      iex> RDF.Serialization.format_by_iri("http://www.w3.org/ns/formats/Turtle")
      RDF.Turtle
      iex> RDF.Serialization.format_by_iri(~I<http://www.w3.org/ns/formats/N-Quads>)
      RDF.NQuads
      iex> RDF.Serialization.format_by_iri("http://www.w3.org/ns/formats/JSON-LD")
      nil  # unless json_ld is defined as a dependency of the application
  """
  @spec format_by_iri(RDF.IRI.coercible()) :: format | nil
  def format_by_iri(iri)
  def format_by_iri(nil), do: nil

  def format_by_iri(iri) do
    iri = RDF.IRI.new(iri)
    Enum.find(@formats, &(Code.ensure_loaded?(&1) and &1.iri() == iri))
  end

  @doc """
  Returns the `RDF.Serialization.Format` with the given IRI, if available.

  As opposed to `format_by_iri/1`, it raises an
  `RDF.Serialization.UnknownFormatError` if no available format has the IRI.
  """
  @spec format_by_iri!(RDF.IRI.coercible()) :: format
  def format_by_iri!(iri), do: format_by_iri(iri) || raise(UnknownFormatError, iri: iri)

  defp downcase(string), do: String.downcase(string, :ascii)

  # The media type without its parameters: the type and the subtype are tokens, so the
  # first semicolon ends them, and whitespace is only allowed around it.
  defp essence(media_type) do
    if essence?(media_type) do
      media_type
    else
      case :binary.match(media_type, ";") do
        {position, _} -> media_type |> binary_part(0, position) |> String.trim() |> downcase()
        :nomatch -> media_type |> String.trim() |> downcase()
      end
    end
  end

  # Whether there is nothing to normalize, which is the usual case and cheaper to find out than to normalize.
  defp essence?(<<char, rest::binary>>)
       when char > ?\s and char < 0x7F and char != ?; and (char < ?A or char > ?Z),
       do: essence?(rest)

  defp essence?(<<>>), do: true
  defp essence?(_), do: false

  @format_doc """
  The format must be specified with the `:format` option and a name of the
  format or with the `:media_type` option and a media type of the format.
  A format which is specified, but not available, is an error.
  """

  @file_format_doc """
  The format can be specified with the `:format` option and a name of the
  format or with the `:media_type` option and a media type of the format. If
  none of these are given, the format gets inferred from the extension of the
  given file name. A format which is specified, but not available, is an
  error, also when the extension would tell the format.
  """

  @decoder_doc """
  Please refer to the documentation of the decoder of a RDF serialization format
  for format-specific options. Since the format is only known at runtime here,
  an option the decoder of the format doesn't know is ignored, while it is an
  error on the functions of the format module. All other options must be given
  only once.
  """

  @encoder_doc """
  Please refer to the documentation of the encoder of a RDF serialization format
  for format-specific options. Since the format is only known at runtime here,
  an option the encoder of the format doesn't know is ignored, while it is an
  error on the functions of the format module. All other options must be given
  only once.
  """

  @doc """
  Deserializes a graph or dataset from a string.

  #{@format_doc}

  #{@decoder_doc}
  """
  @spec read_string(String.t(), keyword) ::
          {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}
  def read_string(content, opts) do
    with {:ok, format, opts} <- format_with_opts(opts, :read_string) do
      format.read_string(content, opts)
    end
  end

  @doc """
  Deserializes a graph or dataset from a string.

  As opposed to `read_string/2`, it raises an exception if an error occurs.

  #{@format_doc}

  #{@decoder_doc}
  """
  @spec read_string!(String.t(), keyword) :: Graph.t() | Dataset.t()
  def read_string!(content, opts) do
    {format, opts} = format_with_opts!(opts, :read_string)
    format.read_string!(content, opts)
  end

  @doc """
  Deserializes a graph or dataset from a stream.

  #{@format_doc}

  #{@decoder_doc}
  """
  @spec read_stream(Enumerable.t(), keyword) ::
          {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}
  def read_stream(stream, opts) do
    with {:ok, format, opts} <- format_with_opts(opts, :read_stream) do
      format.read_stream(stream, opts)
    end
  end

  @doc """
  Deserializes a graph or dataset from a stream.

  As opposed to `read_stream/2`, it raises an exception if an error occurs.

  #{@format_doc}

  #{@decoder_doc}
  """
  @spec read_stream!(Enumerable.t(), keyword) :: Graph.t() | Dataset.t()
  def read_stream!(stream, opts) do
    {format, opts} = format_with_opts!(opts, :read_stream)
    format.read_stream!(stream, opts)
  end

  @doc """
  Deserializes a graph or dataset from a file.

  ## Options

  #{@file_format_doc}

  Other available serialization-independent options:

  #{Options.docs(:read_file)}

  #{@decoder_doc}
  """
  @spec read_file(Path.t(), keyword) :: {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}
  def read_file(file, opts \\ []) do
    with {:ok, format, opts} <- format_with_opts(opts, :read_file, file) do
      format.read_file(file, opts)
    end
  end

  @doc """
  Deserializes a graph or dataset from a file.

  As opposed to `read_file/2`, it raises an exception if an error occurs.

  #{@file_format_doc}

  See `read_file/2` for the available format-independent options.

  #{@decoder_doc}
  """
  @spec read_file!(Path.t(), keyword) :: Graph.t() | Dataset.t()
  def read_file!(file, opts \\ []) do
    {format, opts} = format_with_opts!(opts, :read_file, file)
    format.read_file!(file, opts)
  end

  @doc """
  Serializes RDF data to a string.

  #{Options.data_doc()}
  It returns an `{:ok, string}` tuple, with `string` being the serialized graph or
  dataset, or `{:error, exception}` if an error occurs.

  ## Options

  #{@format_doc}

  Other available serialization-independent options:

  #{Options.docs(:write_string)}

  #{@encoder_doc}
  """
  @spec write_string(Format.write_data(), keyword) :: {:ok, String.t()} | {:error, Exception.t()}
  def write_string(data, opts) do
    with {:ok, format, opts} <- format_with_opts(opts, :write_string) do
      format.write_string(data, opts)
    end
  end

  @doc """
  Serializes RDF data to a string.

  As opposed to `write_string/2`, it raises an exception if an error occurs.

  #{@format_doc}

  See `write_string/2` for the available format-independent options.

  #{@encoder_doc}
  """
  @spec write_string!(Format.write_data(), keyword) :: String.t()
  def write_string!(data, opts) do
    {format, opts} = format_with_opts!(opts, :write_string)
    format.write_string!(data, opts)
  end

  @doc """
  Serializes RDF data to a stream.

  It raises an exception, if the format doesn't support streaming or the data
  can't be serialized.

  ## Options

  #{@format_doc}

  Other available serialization-independent options:

  #{Options.docs(:write_stream)}

  #{@encoder_doc}
  """
  @spec write_stream(Format.write_data(), keyword) :: Enumerable.t()
  def write_stream(data, opts) do
    {format, opts} = format_with_opts!(opts, :write_stream)
    format.write_stream(data, opts)
  end

  @doc """
  Serializes RDF data to a file.

  ## Options

  #{@file_format_doc}

  Other available serialization-independent options:

  #{Options.docs(:write_file)}

  #{@encoder_doc}
  """
  @spec write_file(Format.write_data(), Path.t(), keyword) :: :ok | {:error, Exception.t()}
  def write_file(data, path, opts \\ []) do
    with {:ok, format, opts} <- format_with_opts(opts, :write_file, path) do
      format.write_file(data, path, opts)
    end
  end

  @doc """
  Serializes RDF data to a file.

  As opposed to `write_file/3`, it raises an exception if an error occurs.

  #{@file_format_doc}

  See `write_file/3` for the available format-independent options.

  #{@encoder_doc}
  """
  @spec write_file!(Format.write_data(), Path.t(), keyword) :: :ok
  def write_file!(data, path, opts \\ []) do
    {format, opts} = format_with_opts!(opts, :write_file, path)
    format.write_file!(data, path, opts)
  end

  defp format_with_opts(opts, function, file \\ nil)

  defp format_with_opts([], _function, file) do
    with {:ok, format} <- detect_format([], file), do: {:ok, format, []}
  end

  defp format_with_opts(opts, function, file) do
    {detection_opts, opts} = Keyword.split(opts, [:format, :media_type])
    Options.check_duplicates!(detection_opts)

    with {:ok, format} <- detect_format(detection_opts, file) do
      {:ok, format, format_opts(format, opts, function)}
    end
  end

  defp format_with_opts!(opts, function, file \\ nil) do
    case format_with_opts(opts, function, file) do
      {:ok, format, opts} -> {format, opts}
      {:error, error} -> raise error
    end
  end

  defp format_opts(_format, [], _function), do: []

  defp format_opts(format, opts, function) do
    Options.applicable(opts, function, codec(format, function))
  end

  defp codec(format, function) when function in [:read_string, :read_stream, :read_file],
    do: format.decoder()

  defp codec(format, _), do: format.encoder()

  defp detect_format(opts, file) do
    name = Keyword.get(opts, :format)
    media_type = Keyword.get(opts, :media_type)

    cond do
      not is_nil(name) -> detected(format(name), name: name)
      not is_nil(media_type) -> detected(format_by_media_type(media_type), media_type: media_type)
      not is_nil(file) -> detected(file |> Path.extname() |> format_by_extension(), file: file)
      true -> {:error, %UnknownFormatError{}}
    end
  end

  defp detected(nil, criterion), do: {:error, struct!(UnknownFormatError, criterion)}
  defp detected(format, _criterion), do: {:ok, format}
end
