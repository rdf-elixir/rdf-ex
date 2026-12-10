defmodule RDF.Serialization do
  @moduledoc """
  Functions for working with RDF serializations generically.

  Besides some reflection functions regarding available serialization formats,
  this module includes the full serialization reader and writer API from the
  serialization format modules.
  As opposed to calling the reader and writer functions statically on the
  serialization format module, they can be used more dynamically on this module
  either by providing the format by name or media type with the `:format` option
  or in the case of the read and write function on files by relying on detection
  of the format by file extension.
  """

  alias RDF.{Dataset, Graph}
  alias RDF.Serialization.{Format, Options, UnknownFormatError}

  @type format :: module

  @formats [
    RDF.Turtle,
    RDF.TriG,
    JSON.LD,
    RDF.NTriples,
    RDF.NQuads,
    RDF.XML
  ]

  @doc """
  The list of all known `RDF.Serialization.Format`s in the RDF.ex eco-system.

  Note: Not all known formats might be available to an application, see `available_formats/0`.

  ## Examples

      iex> RDF.Serialization.formats
      #{inspect(@formats)}

  """
  @spec formats :: [format]
  def formats, do: @formats

  @doc """
  The list of all available `RDF.Serialization.Format`s in an application.

  A known format might not be available in an application, when the format is
  implemented in an external library and this not specified as a Mix dependency
  of this application.

  ## Examples

      iex> RDF.Serialization.available_formats
      [RDF.Turtle, RDF.TriG, RDF.NTriples, RDF.NQuads]

  """
  @spec available_formats :: [format]
  def available_formats do
    Enum.filter(@formats, &Code.ensure_loaded?/1)
  end

  @doc """
  Returns the `RDF.Serialization.Format` with the given name, if available.

  ## Examples

      iex> RDF.Serialization.format(:turtle)
      RDF.Turtle
      iex> RDF.Serialization.format("turtle")
      RDF.Turtle
      iex> RDF.Serialization.format(:jsonld)
      nil  # unless json_ld is defined as a dependency of the application
  """
  @spec format(String.t() | atom) :: format | nil
  def format(name)

  def format(name) when is_binary(name) do
    name
    |> String.to_existing_atom()
    |> format()
  rescue
    ArgumentError -> nil
  end

  def format(name) do
    format_where(fn format -> format.name() == name end)
  end

  @doc """
  Returns the `RDF.Serialization.Format` with the given media type, if available.

  ## Examples

      iex> RDF.Serialization.format_by_media_type("text/turtle")
      RDF.Turtle
      iex> RDF.Serialization.format_by_media_type("application/ld+json")
      nil  # unless json_ld is defined as a dependency of the application
  """
  @spec format_by_media_type(String.t()) :: format | nil
  def format_by_media_type(media_type) do
    format_where(fn format -> format.media_type() == media_type end)
  end

  @doc """
  Returns the proper `RDF.Serialization.Format` for the given file extension, if available.

  ## Examples

      iex> RDF.Serialization.format_by_extension("ttl")
      RDF.Turtle
      iex> RDF.Serialization.format_by_extension(".ttl")
      RDF.Turtle
      iex> RDF.Serialization.format_by_extension("jsonld")
      nil  # unless json_ld is defined as a dependency of the application
  """
  @spec format_by_extension(String.t()) :: format | nil
  def format_by_extension(extension)

  def format_by_extension("." <> extension), do: format_by_extension(extension)

  def format_by_extension(extension) do
    format_where(fn format -> format.extension() == extension end)
  end

  defp format_where(fun) do
    @formats
    |> Stream.filter(&Code.ensure_loaded?/1)
    |> Enum.find(fun)
  end

  @format_doc """
  The format must be specified with the `format` option and a format name or the
  `media_type` option and the media type of the format.
  """

  @file_format_doc """
  The format can be specified with the `format` option and a format name or the
  `media_type` option and the media type of the format. If none of these are
  given, the format gets inferred from the extension of the given file name.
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

    if format =
         (name && format(name)) || (media_type && format_by_media_type(media_type)) ||
           (file && file |> Path.extname() |> format_by_extension()) do
      {:ok, format}
    else
      {:error, %UnknownFormatError{name: name, media_type: media_type, file: file}}
    end
  end
end
