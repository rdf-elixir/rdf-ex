defmodule RDF.IRI.InvalidError do
  defexception [:message]
end

defmodule RDF.Literal.InvalidError do
  defexception [:message]
end

defmodule RDF.Triple.InvalidSubjectError do
  defexception [:subject]

  def message(%{subject: subject}) do
    "'#{inspect(subject)}' is not a valid subject of a RDF.Triple"
  end
end

defmodule RDF.Triple.InvalidPredicateError do
  defexception [:predicate]

  def message(%{predicate: predicate}) do
    "'#{inspect(predicate)}' is not a valid predicate of a RDF.Triple"
  end
end

defmodule RDF.Quad.InvalidGraphContextError do
  defexception [:graph_context]

  def message(%{graph_context: graph_context}) do
    "'#{inspect(graph_context)}' is not a valid graph context of a RDF.Quad"
  end
end

defmodule RDF.Graph.EmptyDescriptionError do
  defexception [:subject]

  def message(%{subject: subject}) do
    """
    RDF.Graph with empty description about '#{inspect(subject)}' detected.
    Empty descriptions in a graph lead to inconsistent behaviour. The RDF.Graph API
    should ensure that this never happens. So this probably happened by changing the
    contents of the RDF.Graph struct directly, which is strongly discouraged.
    You should always use the RDF.Graph API to change the content of a graph.
    If this happened while using the RDF.Graph API, this is a bug.
    Please report this at https://github.com/rdf-elixir/rdf-ex/issues and describe the
    circumstances how this happened.
    """
  end
end

defmodule RDF.XSD.Datatype.MismatchError do
  defexception [:value, :expected_type]

  def message(%{value: value, expected_type: expected_type}) do
    "'#{inspect(value)}' is not a #{expected_type}"
  end
end

defmodule RDF.Vocabulary.Namespace.CompileError do
  defexception [:message]
end

defmodule RDF.Namespace.InvalidTermError do
  defexception [:message]
end

defmodule RDF.Namespace.UndefinedTermError do
  defexception [:message]
end

defmodule RDF.Query.InvalidError do
  defexception [:message]
end

defmodule RDF.Resource.Generator.ConfigError do
  defexception [:message]
end

defmodule RDF.Serialization.ParseError do
  @moduledoc """
  Raised or returned when a serialization can not be parsed.

  - `format` - the `RDF.Serialization.Format` module of the serialization
  - `line` - the line of the error, when known; when reading from a stream,
    the number of the stream element
  - `description` - what went wrong
  """
  defexception [:format, :line, :description]

  def message(%{format: format, line: line, description: description}) do
    "#{label(format)}parse error#{if line, do: " on line #{line}"}: #{description}"
  end

  defp label(nil), do: ""
  defp label(format), do: format.label() <> " "
end

defmodule RDF.Serialization.EncodeError do
  @moduledoc """
  Raised or returned when an encoder can not encode the given data.

  - `format` - the `RDF.Serialization.Format` module of the serialization
  - `description` - what can not be encoded and why
  """
  defexception [:format, :description]

  def message(%{format: format, description: description}) do
    "#{label(format)}encode error: #{description}"
  end

  defp label(nil), do: ""
  defp label(format), do: format.label() <> " "
end

defmodule RDF.Serialization.InvalidEncodingError do
  @moduledoc """
  Raised or returned when the input of a serialization is not valid UTF-8.

  - `format` - the `RDF.Serialization.Format` module of the serialization
  - `offset` - the byte offset of the first invalid sequence, when known
  """
  defexception [:format, :offset]

  def message(%{format: format, offset: offset}) do
    "the #{label(format)}input is not valid UTF-8" <>
      if(offset, do: " (invalid byte sequence at offset #{offset})", else: "")
  end

  defp label(nil), do: ""
  defp label(format), do: format.label() <> " "
end

defmodule RDF.Serialization.UnknownFormatError do
  @moduledoc """
  Raised or returned when no available serialization format could be determined.

  The fields hold what the format was looked up by and are `nil` when a
  criterion was not used:

  - `name` - a format name
  - `media_type` - a media type
  - `extension` - a file extension
  - `iri` - a format IRI
  - `file` - a file name, from whose extension the format is derived

  The read and write functions set the criterion the format was to be
  determined by: the `:format` option, else the `:media_type` option, else
  the file name.
  """
  defexception [:name, :media_type, :extension, :iri, :file]

  def message(%{name: nil, media_type: nil, extension: nil, iri: nil, file: nil}) do
    "unable to detect serialization format: no format specified"
  end

  def message(error) do
    criteria =
      [
        error.name && "name #{inspect(error.name)}",
        error.media_type && "media type #{inspect(error.media_type)}",
        error.extension && "extension #{inspect(error.extension)}",
        error.iri && "IRI #{inspect(error.iri)}",
        error.file && "file name #{inspect(error.file)}"
      ]
      |> Enum.filter(& &1)
      |> Enum.join(", ")

    "unable to detect serialization format: no available format for #{criteria}"
  end
end

defmodule RDF.Serialization.UnsupportedCapabilityError do
  @moduledoc """
  Raised or returned when a serialization format does not support a requested capability.

  - `format` - the `RDF.Serialization.Format` module
  - `capability` - one of `:read`, `:write`, `:read_stream` or `:write_stream`
  - `option` - the option which is not available with the capability, when the
    capability is supported in general
  """
  defexception [:format, :capability, :option]

  def message(%{format: format, capability: capability, option: nil}) do
    "#{format.label()} does not support #{capability(capability)}"
  end

  def message(%{format: format, capability: capability, option: option}) do
    "#{format.label()} does not support #{capability(capability)} with the #{inspect(option)} option"
  end

  defp capability(:read), do: "reading"
  defp capability(:write), do: "writing"
  defp capability(:read_stream), do: "reading from streams"
  defp capability(:write_stream), do: "writing to streams"
end

defmodule RDF.Serialization.NamedGraphsUnsupportedError do
  @moduledoc """
  Raised or returned when a dataset with named graphs should be written in a
  serialization format for graphs.

  - `format` - the `RDF.Serialization.Format` module
  """
  defexception [:format]

  def message(%{format: format}) do
    "#{format.label()} can not represent the named graphs of the given dataset. " <>
      "Use the option `on_named_graphs: :merge` to write the union of all graphs."
  end
end

defmodule RDF.Serialization.RDFStarUnsupportedError do
  @moduledoc """
  Raised or returned when data with quoted triples should be written in a
  serialization format without RDF-star support.

  - `format` - the `RDF.Serialization.Format` module
  """
  defexception [:format]

  def message(%{format: format}) do
    "#{format.label()} can not represent the quoted triples of the given data. " <>
      "Remove them with `without_star_statements/1` when the loss is intended."
  end
end
