defmodule RDF.Serialization.Writer do
  @moduledoc !"""
             General functions for writing the statements of a RDF data structure to a file, string or stream.

             These functions are not intended for direct use, but instead via the automatically
             generated functions with the same name on a `RDF.Serialization.Format`, which
             pass themselves as the format.

             They are the place of everything the encoders of all formats have in common:
             the capability checks, the validation of the options, the preparation of the
             given data for the encoder, the file handling with the decision whether a file
             is written through a stream, and the shape of the errors.
             Whatever goes wrong while writing is returned by the non-bang functions as an
             exception struct. Only invalid arguments and the bugs of an encoder raise in
             both variants.
             """

  alias RDF.{Dataset, Description, Graph}

  alias RDF.Serialization.{
    EncodeError,
    Format,
    NamedGraphsUnsupportedError,
    Options,
    RDFStarUnsupportedError,
    UnsupportedCapabilityError
  }

  # What can be raised while a stream is consumed, besides invalid statements: the error of
  # an encoder for data it can't encode and, for a lazy stream of statements, the errors of
  # the options applied to each statement and of its source. Every other exception of an
  # encoder is a bug, which must not be returned as if something was wrong with the data.
  @stream_errors [
    EncodeError,
    NamedGraphsUnsupportedError,
    RDFStarUnsupportedError,
    File.Error,
    IO.StreamError
  ]

  @default_file_mode ~w[write exclusive]a
  @default_stream_mode :iodata

  # the size in bytes from which on the collected elements of a stream are written
  @block_size 64 * 1024

  # the encodings a file can be opened with
  @encodings [
    :latin1,
    :unicode,
    :utf8,
    :utf16,
    {:utf16, :big},
    {:utf16, :little},
    :utf32,
    {:utf32, :big},
    {:utf32, :little}
  ]

  @spec write_string(module, Format.write_data(), keyword) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def write_string(format, data, opts \\ []) do
    with {:ok, encoder} <- encoder(format) do
      {writer_opts, encoder_opts} = Options.validate!(opts, :write_string, encoder)

      with {:ok, data} <- encoder_input(data, format, encoder, writer_opts) do
        encoder.encode(data, encoder_opts(encoder_opts, writer_opts))
      end
    end
  rescue
    error in @stream_errors -> {:error, error}
  end

  @spec write_string!(module, Format.write_data(), keyword) :: String.t()
  def write_string!(format, data, opts \\ []) do
    encoder = ok!(encoder(format))
    {writer_opts, encoder_opts} = Options.validate!(opts, :write_string, encoder)

    data
    |> encoder_input(format, encoder, writer_opts)
    |> ok!()
    |> encoder.encode!(encoder_opts(encoder_opts, writer_opts))
  end

  @spec write_stream(module, Format.write_data(), keyword) :: Enumerable.t()
  def write_stream(format, data, opts \\ []) do
    encoder = ok!(encoder(format))
    {writer_opts, encoder_opts} = Options.validate!(opts, :write_stream, encoder)
    stream_mode = Keyword.get(writer_opts, :mode)
    ok!(stream_mode(stream_mode || true, format, encoder, encoder_opts))
    encoder_opts = encoder_opts(encoder_opts, writer_opts)

    data
    |> encoder_input(format, encoder, writer_opts)
    |> ok!()
    |> encoder.stream(
      if(stream_mode, do: Keyword.put(encoder_opts, :mode, stream_mode), else: encoder_opts)
    )
  end

  @spec write_file(module, Format.write_data(), Path.t(), keyword) ::
          :ok | {:error, Exception.t()}
  def write_file(format, data, path, opts \\ []) do
    with {:ok, encoder} <- encoder(format) do
      {writer_opts, encoder_opts} = Options.validate!(opts, :write_file, encoder)

      with {:ok, stream_mode} <-
             writer_opts |> Keyword.get(:stream) |> stream_mode(format, encoder, encoder_opts),
           {:ok, data} <- encoder_input(data, format, encoder, writer_opts) do
        do_write_file(
          stream_mode,
          encoder,
          data,
          path,
          file_mode(writer_opts),
          encoder_opts(encoder_opts, writer_opts)
        )
      end
    end
  rescue
    error in @stream_errors -> {:error, error}
  end

  defp do_write_file(false, encoder, data, path, file_mode, opts) do
    with {:ok, encoded_string} <- encoder.encode(data, opts) do
      write_elements([encoded_string], path, file_mode)
    end
  end

  # The `:read` mode would keep an existing file from being truncated, so it is dropped
  # for a stream, like `File.stream!/2` does.
  defp do_write_file(stream_mode, encoder, data, path, file_mode, opts) do
    data
    |> encoder.stream(Keyword.put(opts, :mode, stream_mode))
    |> write_elements(path, List.delete(file_mode, :read))
  end

  @spec write_file!(module, Format.write_data(), Path.t(), keyword) :: :ok
  def write_file!(format, data, path, opts \\ []) do
    encoder = ok!(encoder(format))
    {writer_opts, encoder_opts} = Options.validate!(opts, :write_file, encoder)

    stream_mode =
      writer_opts |> Keyword.get(:stream) |> stream_mode(format, encoder, encoder_opts) |> ok!()

    data = ok!(encoder_input(data, format, encoder, writer_opts))

    do_write_file!(
      stream_mode,
      encoder,
      data,
      path,
      file_mode(writer_opts),
      encoder_opts(encoder_opts, writer_opts)
    )
  end

  defp do_write_file!(false, encoder, data, path, file_mode, opts) do
    write_elements([encoder.encode!(data, opts)], path, file_mode)
  end

  defp do_write_file!(stream_mode, encoder, data, path, file_mode, opts) do
    do_write_file(stream_mode, encoder, data, path, file_mode, opts)
  end

  # Writes the elements of a stream to a file and raises a `File.Error` if that fails.
  #
  # Every write is a system call, which costs more than the encoding of a statement, so
  # the elements are collected and written in blocks. The last block is also written when
  # the stream raises: the file contains everything up to that point then.
  defp write_elements(elements, path, file_mode) do
    {encoding, file_mode} = encoding(file_mode)
    device = open!(path, file_mode, encoding)

    elements
    |> Stream.transform(
      fn -> {:ok, [], 0} end,
      &collect_element(&1, &2, device, encoding),
      fn {:ok, block, _size} -> {[], write_block(device, block, encoding)} end,
      &finish_file(&1, device, encoding, path)
    )
    |> Stream.run()
  end

  # A raw device ignores an encoding, so an invalid one has to be rejected here, before
  # an existing file is truncated.
  defp open!(path, _file_mode, encoding) when encoding not in @encodings do
    raise file_error(:badarg, path)
  end

  defp open!(path, file_mode, _encoding) do
    case File.open(path, [:raw, :write | file_mode]) do
      {:ok, device} -> device
      {:error, reason} -> raise file_error(reason, path)
    end
  end

  defp collect_element(element, {:ok, block, size}, device, encoding) do
    block = [block, element]
    size = size + IO.iodata_length(element)

    if size < @block_size do
      {[], {:ok, block, size}}
    else
      case write_block(device, block, encoding) do
        :ok -> {[], {:ok, [], 0}}
        {:error, _} = error -> {:halt, error}
      end
    end
  end

  # There is still a block only if the stream raised. An error of the file is ignored then,
  # since it would replace the exception of the stream.
  defp finish_file({:ok, block, _size}, device, encoding, _path) do
    write_block(device, block, encoding)
    :file.close(device)
  end

  # The device is closed in any case, but its error only counts if there is no earlier one.
  defp finish_file(written, device, _encoding, path) do
    closed = :file.close(device)

    with :ok <- written, :ok <- closed do
      :ok
    else
      {:error, reason} -> raise file_error(reason, path)
    end
  end

  # The encoders emit UTF-8, so only another encoding needs a conversion. It is done here,
  # since `:file.write/2` takes every byte for a character on a device with an encoding.
  # The block is joined first, since `:unicode` takes the bytes in a list for characters.
  defp write_block(device, block, :utf8), do: :file.write(device, block)

  defp write_block(device, block, encoding) do
    case block |> IO.iodata_to_binary() |> :unicode.characters_to_binary(:utf8, encoding) do
      encoded when is_binary(encoded) -> :file.write(device, encoded)
      _ -> {:error, :no_translation}
    end
  end

  defp encoding(file_mode) do
    case List.keytake(file_mode, :encoding, 0) do
      {{:encoding, encoding}, file_mode} -> {encoding, file_mode}
      nil -> {:utf8, List.delete(file_mode, :utf8)}
    end
  end

  defp file_error(reason, path) do
    %File.Error{reason: reason, action: "write to file", path: IO.chardata_to_string(path)}
  end

  defp encoder(format) do
    if encoder = format.encoder() do
      {:ok, encoder}
    else
      {:error, %UnsupportedCapabilityError{format: format, capability: :write}}
    end
  end

  # The `:rdf_star` option is an option of the writer and of the encoders with RDF-star support.
  defp encoder_opts(encoder_opts, []), do: encoder_opts

  defp encoder_opts(encoder_opts, writer_opts) do
    case Keyword.fetch(writer_opts, :rdf_star) do
      {:ok, rdf_star} -> Keyword.put(encoder_opts, :rdf_star, rdf_star)
      :error -> encoder_opts
    end
  end

  # A file is written through a stream, if the `:stream` option demands it; without the
  # option, if the encoder prefers it and no option is set which needs the whole document.
  # Where a stream is demanded, such an option is an error: a stream which collects and
  # sorts its elements first would hide the costs it is used to avoid.
  defp stream_mode(nil, _format, encoder, encoder_opts) do
    if encoder.streaming() == :preferred and is_nil(non_streaming_option(encoder, encoder_opts)) do
      {:ok, @default_stream_mode}
    else
      {:ok, false}
    end
  end

  defp stream_mode(false, _format, _encoder, _encoder_opts), do: {:ok, false}

  defp stream_mode(stream_mode, format, encoder, encoder_opts) do
    cond do
      not encoder.stream_support?() ->
        {:error, %UnsupportedCapabilityError{format: format, capability: :write_stream}}

      option = non_streaming_option(encoder, encoder_opts) ->
        {:error,
         %UnsupportedCapabilityError{format: format, capability: :write_stream, option: option}}

      stream_mode == true ->
        {:ok, @default_stream_mode}

      true ->
        {:ok, stream_mode}
    end
  end

  defp non_streaming_option(_encoder, []), do: nil

  defp non_streaming_option(encoder, encoder_opts) do
    Enum.find(
      encoder.non_streaming_options(),
      &(Keyword.get(encoder_opts, &1) not in [nil, false])
    )
  end

  defp file_mode(opts) do
    opts
    |> Keyword.get(:file_mode, @default_file_mode)
    |> List.wrap()
    |> set_force(Keyword.get(opts, :force))
    |> set_gzip(Keyword.get(opts, :gzip))
  end

  defp set_force(file_mode, true), do: List.delete(file_mode, :exclusive)
  defp set_force(file_mode, _), do: file_mode

  defp set_gzip(file_mode, true), do: [:compressed | file_mode]
  defp set_gzip(file_mode, _), do: file_mode

  defp ok!({:ok, value}), do: value
  defp ok!({:error, error}), do: raise(error)

  ############################################################################
  # The data for the encoder

  # An encoder gets what it declares as its `:input`: the structure of the format or
  # just an enumerable of the statements. The options of the writer apply in both cases,
  # but to the statements of a list, a stream or another `RDF.Data.Source` without
  # building a structure of them first: statement by statement.
  @spec encoder_input(Format.write_data(), module, module, keyword) ::
          {:ok, RDF.Serialization.Encoder.input()} | {:error, Exception.t()}
  defp encoder_input(data, format, encoder, opts) do
    structure_type = format.structure_type()

    case {encoder.input(), kind(data)} do
      {:structure, :source} ->
        structure_type |> to_structure(data, format, opts) |> check_rdf_star(format, opts)

      # An encoder of the structure needs all statements, so a stream is consumed here.
      {:structure, _list_or_stream} ->
        structure_type |> collect_structure(data, format, opts) |> check_rdf_star(format, opts)

      {:statements, :source} ->
        structure_type |> to_statements(data, format, opts) |> check_rdf_star(format, opts)

      {:statements, :list} ->
        structure_type
        |> list_statements(data, format, opts)
        |> check_rdf_star(format, opts)

      # The statements of a stream can only be checked while it is consumed, so the
      # check for quoted triples becomes a part of what is done with each statement.
      {:statements, :stream} ->
        statement_fun =
          structure_type |> statement_fun(format, opts) |> rdf_star_checked(format, opts)

        {:ok, Stream.map(data, statement_fun)}
    end
  end

  defp kind(data) when is_list(data), do: :list
  defp kind(data) when is_function(data, 2), do: :stream

  defp kind(data) do
    cond do
      RDF.Data.Source.impl_for(data) -> :source
      is_struct(data) and Enumerable.impl_for(data) != nil -> :stream
      true -> invalid!(data)
    end
  end

  defp invalid!(data) do
    raise ArgumentError,
          "#{inspect(data)} can not be serialized: " <>
            "expected an RDF.Data.Source, or a list or stream of statements"
  end

  ############################################################################
  # Conversion to the structure of the format

  defp to_structure(:graph, %Graph{} = graph, _, _), do: {:ok, graph}
  defp to_structure(:graph, %Description{} = description, _, _), do: {:ok, Graph.new(description)}

  defp to_structure(:graph, %Dataset{} = dataset, format, opts),
    do: to_graph(dataset, format, opts)

  defp to_structure(:dataset, %Dataset{} = dataset, _, _), do: {:ok, dataset}

  defp to_structure(:dataset, %Graph{} = graph, _, opts) do
    case Keyword.fetch(opts, :default_graph_name) do
      {:ok, graph_name} -> {:ok, graph |> Graph.change_name(graph_name) |> Dataset.new()}
      :error -> {:ok, Dataset.new(graph)}
    end
  end

  defp to_structure(:dataset, %Description{} = description, _, opts) do
    {:ok, Dataset.add(Dataset.new(), description, graph: Keyword.get(opts, :default_graph_name))}
  end

  # Other implementations of the RDF.Data.Source protocol
  defp to_structure(structure_type, source, format, opts) do
    case {structure_type, RDF.Data.Source.structure_type(source)} do
      {:graph, :dataset} ->
        if Keyword.get(opts, :on_named_graphs, :error) == :error and named_graphs?(source) do
          {:error, %NamedGraphsUnsupportedError{format: format}}
        else
          {:ok, RDF.Data.to_graph(source, native: true)}
        end

      {:dataset, :dataset} ->
        {:ok, native_dataset(source)}

      _ ->
        to_structure(structure_type, RDF.Data.to_graph(source, native: true), format, opts)
    end
  end

  # A named graph without statements is not among the quads the dataset is built of,
  # so it is taken from the graph names, if the source knows them.
  defp native_dataset(source) do
    %Dataset{graphs: graphs} = dataset = RDF.Data.to_dataset(source, native: true)

    case RDF.Data.Source.graph_names(source) do
      {:ok, graph_names} ->
        for graph_name <- graph_names,
            graph_name != nil and not is_map_key(graphs, graph_name),
            reduce: dataset do
          dataset -> Dataset.add(dataset, Graph.new(name: graph_name))
        end

      {:error, _} ->
        dataset
    end
  end

  # The graph names of quads decide, whether a list or stream is a graph or a dataset.
  defp collect_structure(:graph, statements, format, opts) do
    statements |> collect_dataset() |> to_graph(format, opts)
  end

  defp collect_structure(:dataset, statements, _, opts) do
    case opts |> Keyword.get(:default_graph_name) |> RDF.coerce_graph_name() do
      nil ->
        {:ok, collect_dataset(statements)}

      graph_name ->
        {:ok,
         statements
         |> Stream.map(fn
           {s, p, o} -> {s, p, o, graph_name}
           statement -> statement
         end)
         |> collect_dataset()}
    end
  end

  # What `Dataset.new/1` does with a list, but for any enumerable, since it doesn't accept
  # streams. Not through `Collectable`, which still accepts statements as lists.
  defp collect_dataset(statements),
    do: Enum.reduce(statements, Dataset.new(), &Dataset.add(&2, &1))

  defp to_graph(%Dataset{} = dataset, format, opts) do
    if named_graphs?(dataset) do
      case Keyword.get(opts, :on_named_graphs, :error) do
        :error -> {:error, %NamedGraphsUnsupportedError{format: format}}
        :merge -> {:ok, merge_graphs(dataset)}
      end
    else
      {:ok, Dataset.default_graph(dataset)}
    end
  end

  defp named_graphs?(%Dataset{graphs: graphs}) do
    case map_size(graphs) do
      0 -> false
      1 -> not is_map_key(graphs, nil)
      _ -> true
    end
  end

  # Another source is asked for its graph names, since a named graph without statements
  # doesn't show up among the statements.
  defp named_graphs?(source), do: not Enum.all?(RDF.Data.graph_names(source), &is_nil/1)

  defp merge_graphs(dataset) do
    dataset
    |> Dataset.named_graphs()
    |> Enum.reduce(Dataset.default_graph(dataset), &Graph.add(&2, &1))
  end

  ############################################################################
  # Statements for an encoder which just enumerates them

  # The RDF.ex data structures are enumerables of their statements. They only have to be
  # converted, where the structure of the format is another one.
  defp to_statements(:graph, %struct{} = data, _, _) when struct in [Graph, Description],
    do: {:ok, data}

  defp to_statements(:graph, %Dataset{} = dataset, format, opts),
    do: to_graph(dataset, format, opts)

  defp to_statements(:dataset, %Dataset{} = dataset, _, _), do: {:ok, dataset}

  defp to_statements(:dataset, %struct{} = data, format, opts)
       when struct in [Graph, Description],
       do: to_structure(:dataset, data, format, opts)

  # Other implementations of the RDF.Data.Source protocol are enumerated through their
  # `reduce/3`. Only the union of named graphs needs a structure: it is a set of statements.
  defp to_statements(structure_type, source, format, opts) do
    case {structure_type, RDF.Data.Source.structure_type(source)} do
      {:graph, :dataset} ->
        cond do
          not named_graphs?(source) ->
            {:ok, Stream.map(source_stream(source), statement_fun(:graph, format, opts))}

          Keyword.get(opts, :on_named_graphs, :error) == :error ->
            {:error, %NamedGraphsUnsupportedError{format: format}}

          true ->
            {:ok, RDF.Data.to_graph(source, native: true)}
        end

      {:dataset, source_type} when source_type != :dataset ->
        opts = Keyword.put_new(opts, :default_graph_name, RDF.Data.Source.graph_name(source))
        {:ok, Stream.map(source_stream(source), statement_fun(:dataset, format, opts))}

      _ ->
        {:ok, source_stream(source)}
    end
  end

  defp source_stream(source), do: &RDF.Data.Source.reduce(source, &1, &2)

  defp list_statements(:graph, statements, format, opts) do
    if triples?(statements) do
      {:ok, statements}
    else
      {:ok, Enum.map(statements, statement_fun(:graph, format, opts))}
    end
  end

  defp list_statements(:dataset, statements, format, opts) do
    if is_nil(Keyword.get(opts, :default_graph_name)) and statements?(statements) do
      {:ok, statements}
    else
      {:ok, Enum.map(statements, statement_fun(:dataset, format, opts))}
    end
  end

  defp triples?([{_, _, _} | rest]), do: triples?(rest)
  defp triples?(rest), do: rest == []

  defp statements?([{_, _, _} | rest]), do: statements?(rest)
  defp statements?([{_, _, _, _} | rest]), do: statements?(rest)
  defp statements?(rest), do: rest == []

  defp statement_fun(:graph, format, opts) do
    on_named_graphs = Keyword.get(opts, :on_named_graphs, :error)
    &triple(&1, on_named_graphs, format)
  end

  defp statement_fun(:dataset, _format, opts) do
    graph_name = opts |> Keyword.get(:default_graph_name) |> RDF.coerce_graph_name()
    &statement(&1, graph_name)
  end

  defp triple({_, _, _} = triple, _, _), do: triple
  defp triple({s, p, o, nil}, _, _), do: {s, p, o}
  defp triple({s, p, o, _}, :merge, _), do: {s, p, o}

  defp triple({_, _, _, _}, :error, format),
    do: raise(%NamedGraphsUnsupportedError{format: format})

  defp triple(invalid, _, _), do: invalid_statement!(invalid)

  defp statement({_, _, _} = triple, nil), do: triple
  defp statement({s, p, o}, graph_name), do: {s, p, o, graph_name}
  defp statement({_, _, _, _} = quad, _), do: quad
  defp statement(invalid, _), do: invalid_statement!(invalid)

  defp invalid_statement!(invalid) do
    raise ArgumentError, "#{inspect(invalid)} can not be serialized: expected a triple or quad"
  end

  ############################################################################
  # Check for quoted triples

  defp check_rdf_star({:error, _} = error, _format, _opts), do: error

  if Application.compile_env(:rdf, :star, true) do
    defp check_rdf_star({:ok, data}, format, opts) do
      if rdf_star_check?(format, opts) and star_statements?(data) do
        {:error, %RDFStarUnsupportedError{format: format}}
      else
        {:ok, data}
      end
    end

    defp rdf_star_checked(statement_fun, format, opts) do
      if rdf_star_check?(format, opts) do
        fn statement ->
          statement = statement_fun.(statement)

          if RDF.Star.Statement.star_statement?(statement),
            do: raise(%RDFStarUnsupportedError{format: format})

          statement
        end
      else
        statement_fun
      end
    end

    defp rdf_star_check?(format, opts) do
      not format.rdf_star_support?() and Keyword.get(opts, :rdf_star, true)
    end

    defp star_statements?(%Graph{} = graph), do: Graph.has_star_statements?(graph)
    defp star_statements?(%Dataset{} = dataset), do: Dataset.has_star_statements?(dataset)

    defp star_statements?(statements),
      do: Enum.any?(statements, &RDF.Star.Statement.star_statement?/1)
  else
    defp check_rdf_star({:ok, _} = ok, _format, _opts), do: ok
    defp rdf_star_checked(statement_fun, _format, _opts), do: statement_fun
  end
end
