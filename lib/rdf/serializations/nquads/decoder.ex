defmodule RDF.NQuads.Decoder do
  @moduledoc """
  A decoder for N-Quads serializations to `RDF.Dataset`s.

  As for all decoders of `RDF.Serialization.Format`s, you normally won't use these
  functions directly, but via one of the `read_` functions on the `RDF.NQuads` format
  module or the generic `RDF.Serialization` module.

  This decoder has no options.
  """

  use RDF.Serialization.Decoder, streaming: :preferred, options: []

  import RDF.Serialization.ParseHelper, only: [error_description: 1]

  alias RDF.Dataset
  alias RDF.Serialization.ParseError

  @impl RDF.Serialization.Decoder
  @spec decode(String.t(), keyword) :: {:ok, Dataset.t()} | {:error, Exception.t()}
  def decode(string, _opts \\ []) do
    with {:ok, ast} <- do_decode(string) do
      {:ok, build_dataset(ast)}
    end
  end

  @doc """
  Decodes an N-Quads serialization from a stream of lines.

  The `line` of an `RDF.Serialization.ParseError` is the number of the element
  of the stream.
  """
  @impl RDF.Serialization.Decoder
  @spec decode_from_stream(Enumerable.t(), keyword) ::
          {:ok, Dataset.t()} | {:error, Exception.t()}
  def decode_from_stream(stream, _opts \\ []) do
    stream
    |> Enum.reduce_while({Dataset.new(), 1}, fn line, {dataset, line_number} ->
      case do_decode(line) do
        {:ok, []} -> {:cont, {dataset, line_number + 1}}
        {:ok, [quads]} -> {:cont, {Dataset.add(dataset, quads), line_number + 1}}
        {:error, %ParseError{} = error} -> {:halt, {:error, %{error | line: line_number}}}
      end
    end)
    |> case do
      {:error, _} = error -> error
      {dataset, _} -> {:ok, dataset}
    end
  end

  defp do_decode(string) do
    with {:ok, tokens, _} <- tokenize(string),
         {:ok, ast} <- parse(tokens) do
      {:ok, ast}
    else
      {:error, {error_line, :ntriples_lexer, error_descriptor}, _error_line_again} ->
        {:error, parse_error(error_line, error_descriptor)}

      {:error, {error_line, :nquads_parser, error_descriptor}} ->
        {:error, parse_error(error_line, error_descriptor)}
    end
  end

  defp parse_error(line, error_descriptor) do
    %ParseError{
      format: RDF.NQuads,
      line: line,
      description: error_description(error_descriptor)
    }
  end

  defp tokenize(content), do: content |> to_charlist() |> :ntriples_lexer.string()

  defp parse(tokens), do: tokens |> :nquads_parser.parse()

  defp build_dataset([]), do: Dataset.new()

  defp build_dataset([quads]) do
    Enum.reduce(quads, Dataset.new(), &Dataset.add(&2, &1))
  end
end
