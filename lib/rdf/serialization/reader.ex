defmodule RDF.Serialization.Reader do
  @moduledoc !"""
             General functions for reading a `RDF.Graph` or `RDF.Dataset` from a serialization file, stream or encoded-string.

             These functions are not intended for direct use, but instead via the automatically
             generated functions with the same name on a `RDF.Serialization.Format`, which
             pass themselves as the format.

             They are the place of everything the decoders of all formats have in common:
             the capability checks, the validation of the options, the file handling
             with the decision whether a file is read through a stream, and the shape of
             the errors. Whatever goes wrong while reading is returned by the non-bang
             functions as an exception struct. Only invalid arguments raise in both variants.
             """

  alias RDF.{Dataset, Graph}
  alias RDF.Serialization.{InvalidEncodingError, Options, UnsupportedCapabilityError}

  @default_file_mode ~w[read utf8]a
  @io_read_mode :eof

  @spec read_string(module, String.t(), keyword) ::
          {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}
  def read_string(format, content, opts \\ []) do
    with {:ok, decoder} <- decoder(format) do
      {_, decoder_opts} = Options.validate!(opts, :read_string, decoder)
      decoder.decode(content, decoder_opts)
    end
  end

  @spec read_string!(module, String.t(), keyword) :: Graph.t() | Dataset.t()
  def read_string!(format, content, opts \\ []) do
    decoder = ok!(decoder(format))
    {_, decoder_opts} = Options.validate!(opts, :read_string, decoder)
    decoder.decode!(content, decoder_opts)
  end

  @spec read_stream(module, Enumerable.t(), keyword) ::
          {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}
  def read_stream(format, stream, opts \\ []) do
    with {:ok, decoder} <- stream_decoder(format) do
      {_, decoder_opts} = Options.validate!(opts, :read_stream, decoder)
      decoder.decode_from_stream(stream, decoder_opts)
    end
  rescue
    error in [File.Error, IO.StreamError] -> {:error, stream_error(error, format)}
  end

  @spec read_stream!(module, Enumerable.t(), keyword) :: Graph.t() | Dataset.t()
  def read_stream!(format, stream, opts \\ []) do
    decoder = ok!(stream_decoder(format))
    {_, decoder_opts} = Options.validate!(opts, :read_stream, decoder)
    decoder.decode_from_stream!(stream, decoder_opts)
  rescue
    error in IO.StreamError -> reraise stream_error(error, format), __STACKTRACE__
  end

  @spec read_file(module, Path.t(), keyword) ::
          {:ok, Graph.t() | Dataset.t()} | {:error, Exception.t()}
  def read_file(format, file, opts \\ []) do
    with {:ok, decoder} <- decoder(format) do
      {reader_opts, decoder_opts} = Options.validate!(opts, :read_file, decoder)

      with {:ok, streaming?} <- streaming(format, decoder, reader_opts) do
        do_read_file(streaming?, format, decoder, file, file_mode(reader_opts), decoder_opts)
      end
    end
  end

  defp do_read_file(false, format, decoder, file, file_mode, opts) do
    with {:ok, content} <- read(format, file, file_mode) do
      decoder.decode(content, opts)
    end
  end

  defp do_read_file(true, format, decoder, file, file_mode, opts) do
    file
    |> file_stream(file_mode, format)
    |> decoder.decode_from_stream(opts)
  rescue
    error in [InvalidEncodingError, File.Error, IO.StreamError] ->
      {:error, stream_error(error, format, file)}
  end

  @spec read_file!(module, Path.t(), keyword) :: Graph.t() | Dataset.t()
  def read_file!(format, file, opts \\ []) do
    decoder = ok!(decoder(format))
    {reader_opts, decoder_opts} = Options.validate!(opts, :read_file, decoder)

    format
    |> streaming(decoder, reader_opts)
    |> ok!()
    |> do_read_file!(format, decoder, file, file_mode(reader_opts), decoder_opts)
  end

  defp do_read_file!(false, format, decoder, file, file_mode, opts) do
    content = ok!(read(format, file, file_mode))
    decoder.decode!(content, opts)
  end

  defp do_read_file!(true, format, decoder, file, file_mode, opts) do
    file
    |> file_stream(file_mode, format)
    |> decoder.decode_from_stream!(opts)
  rescue
    error in IO.StreamError -> reraise stream_error(error, format, file), __STACKTRACE__
  end

  # The lines of a UTF-8 file are read as bytes and checked here, since a device with an
  # encoding is a process of its own, which has to be asked for every single line.
  defp file_stream(file, file_mode, format) do
    case Enum.split_with(file_mode, &(&1 in [:utf8, {:encoding, :utf8}])) do
      {[], file_mode} ->
        File.stream!(file, file_mode)

      {_, file_mode} ->
        file |> File.stream!(file_mode) |> Stream.map(&valid_utf8!(&1, format))
    end
  end

  defp valid_utf8!(line, format) do
    if String.valid?(line), do: line, else: raise(%InvalidEncodingError{format: format})
  end

  defp read(format, file, file_mode) do
    case File.open(file, file_mode, &IO.read(&1, @io_read_mode)) do
      {:ok, :eof} -> {:ok, ""}
      {:ok, {:error, reason}} -> {:error, read_error(reason, format, file)}
      {:ok, content} -> {:ok, content}
      {:error, reason} -> {:error, file_error(reason, file)}
    end
  end

  # the answer of a device, which was opened in a UTF-8 mode, to input which is not UTF-8
  defp read_error({:no_translation, _, _}, format, _), do: %InvalidEncodingError{format: format}
  defp read_error(reason, _, file), do: file_error(reason, file)

  # The errors a stream raises while it is consumed: those of a given stream are kept as
  # they are, while the device of a file reports its errors without the file.
  defp stream_error(%IO.StreamError{reason: {:no_translation, _, _}}, format),
    do: %InvalidEncodingError{format: format}

  defp stream_error(error, _), do: error

  defp stream_error(%IO.StreamError{reason: reason}, format, file),
    do: read_error(reason, format, file)

  defp stream_error(error, _, _), do: error

  defp file_error(reason, file) do
    %File.Error{reason: reason, action: "read file", path: IO.chardata_to_string(file)}
  end

  defp decoder(format) do
    if decoder = format.decoder() do
      {:ok, decoder}
    else
      {:error, %UnsupportedCapabilityError{format: format, capability: :read}}
    end
  end

  defp stream_decoder(format) do
    with {:ok, decoder} <- decoder(format) do
      if decoder.stream_support?() do
        {:ok, decoder}
      else
        {:error, %UnsupportedCapabilityError{format: format, capability: :read_stream}}
      end
    end
  end

  defp streaming(format, decoder, opts) do
    case Keyword.get(opts, :stream) do
      nil ->
        {:ok, decoder.streaming() == :preferred}

      false ->
        {:ok, false}

      _ ->
        if decoder.stream_support?() do
          {:ok, true}
        else
          {:error, %UnsupportedCapabilityError{format: format, capability: :read_stream}}
        end
    end
  end

  defp file_mode(opts) do
    opts
    |> Keyword.get(:file_mode, @default_file_mode)
    |> List.wrap()
    |> set_gzip(Keyword.get(opts, :gzip))
  end

  defp set_gzip(file_mode, true), do: [:compressed | file_mode]
  defp set_gzip(file_mode, _), do: file_mode

  defp ok!({:ok, value}), do: value
  defp ok!({:error, error}), do: raise(error)
end
