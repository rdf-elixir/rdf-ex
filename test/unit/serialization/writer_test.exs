defmodule RDF.Serialization.WriterTest do
  use RDF.Test.Case

  doctest RDF.Serialization.Writer

  alias RDF.Serialization.{
    EncodeError,
    NamedGraphsUnsupportedError,
    RDFStarUnsupportedError,
    UnsupportedCapabilityError
  }

  alias RDF.Test.{
    DatasetFormat,
    GraphFormat,
    StatementsDatasetFormat,
    StatementsGraphFormat,
    StreamingFormat
  }

  alias RDF.{NTriples, Turtle}

  @moduletag :tmp_dir

  defmodule FailingFormat do
    use RDF.Serialization.Format, name: :failing, structure_type: :graph, decoder: nil

    defmodule Error do
      defexception message: "encoding failed"
    end

    defmodule Encoder do
      use RDF.Serialization.Encoder

      @impl true
      def encode(_data, _opts \\ []), do: {:error, %Error{}}
    end
  end

  defmodule FailingStreamFormat do
    use RDF.Serialization.Format, name: :failing_stream, structure_type: :graph, decoder: nil

    defmodule Encoder do
      # fails with the exception in the `:error` option, in a stream after the first element
      # or, with the `:eager` option, before there is a stream
      use RDF.Serialization.Encoder, streaming: :preferred

      @impl true
      def encode(_graph, opts \\ []), do: {:error, Keyword.fetch!(opts, :error)}

      @impl true
      def stream(_graph, opts \\ []) do
        error = Keyword.fetch!(opts, :error)
        if Keyword.get(opts, :eager), do: raise(error)
        Stream.concat(["first"], Stream.map([error], &raise/1))
      end
    end
  end

  defmodule BytesFormat do
    use RDF.Serialization.Format, name: :bytes, structure_type: :graph, decoder: nil

    defmodule Encoder do
      use RDF.Serialization.Encoder, streaming: :preferred

      @impl true
      def encode(graph, _opts \\ []), do: NTriples.write_string(graph)

      @impl true
      def stream(graph, _opts \\ []), do: [graph |> encode!() |> :binary.bin_to_list()]
    end
  end

  @triple {EX.S, EX.p(), EX.O}
  @other_triple {EX.S2, EX.p(), EX.O2}
  @ntriple "<http://example.com/S> <http://example.com/p> <http://example.com/O> .\n"

  # the triples as statements of RDF terms, as an encoder of statements gets them
  @statement RDF.triple(@triple)
  @other_statement RDF.triple(@other_triple)
  @quad RDF.quad({EX.S2, EX.p(), EX.O2, EX.Graph})

  defp encoded_data do
    assert_received {:encode, data, _}
    data
  end

  # With 2,000 statements an N-Triples file is written in several blocks.
  defp numbered_statements(count), do: for(i <- 1..count//1, do: RDF.triple({EX.S, EX.p(), i}))

  # Another VM in which no file can grow beyond a block of 512 or 1024 bytes. The signal for
  # this has to be ignored for a write to fail with an error.
  defp start_peer_with_file_size_limit do
    command = ~c"trap '' XFSZ; ulimit -f 1; exec \"$0\" \"$@\""
    erl = :filename.join([:code.root_dir(), ~c"bin", ~c"erl"])

    {:ok, peer, _node} =
      :peer.start_link(%{
        connection: :standard_io,
        exec: {~c"/bin/sh", [~c"-c", command, erl]},
        args: [~c"-pa" | :code.get_path()]
      })

    peer
  end

  # an RDF.Data.Source which is no struct and knows the names of its graphs
  defp agent(data) do
    {:ok, agent} = Agent.start_link(fn -> data end)
    agent
  end

  describe "data given to the encoder of a graph format" do
    test "a graph is passed as it is" do
      graph = Graph.new(@triple, name: EX.Graph, prefixes: [ex: EX])

      assert GraphFormat.write_string(graph) == {:ok, "encoded"}
      assert encoded_data() == graph
    end

    test "a description becomes a graph" do
      assert GraphFormat.write_string(Description.new(EX.S, init: @triple)) == {:ok, "encoded"}
      assert encoded_data() == Graph.new(@triple)
    end

    test "a dataset without named graphs becomes its default graph" do
      graph = Graph.new(@triple, prefixes: [ex: EX])

      assert GraphFormat.write_string(Dataset.new(graph)) == {:ok, "encoded"}
      assert encoded_data() == graph

      assert GraphFormat.write_string(Dataset.new()) == {:ok, "encoded"}
      assert encoded_data() == Graph.new()
    end

    test "a dataset with named graphs is an error by default" do
      error = {:error, %NamedGraphsUnsupportedError{format: GraphFormat}}

      assert GraphFormat.write_string(Dataset.new({EX.S, EX.p(), EX.O, EX.Graph})) == error

      assert GraphFormat.write_string(Dataset.new(Graph.new(name: EX.Graph)),
               on_named_graphs: :error
             ) == error

      assert GraphFormat.write_file(Dataset.new({EX.S, EX.p(), EX.O, EX.Graph}), "foo") == error

      assert_raise NamedGraphsUnsupportedError, fn ->
        GraphFormat.write_string!(Dataset.new({EX.S, EX.p(), EX.O, EX.Graph}))
      end

      refute_received {:encode, _, _}
    end

    test "a dataset with named graphs is merged with `on_named_graphs: :merge`" do
      dataset =
        Dataset.new()
        |> Dataset.add(Graph.new(@triple, prefixes: [ex: EX]))
        |> Dataset.add(Graph.new(@other_triple, name: EX.Graph, prefixes: [foo: EX.Foo]))

      assert GraphFormat.write_string(dataset, on_named_graphs: :merge) == {:ok, "encoded"}

      assert encoded_data() ==
               Graph.new([@triple, @other_triple], prefixes: [ex: EX, foo: EX.Foo])

      assert GraphFormat.write_string(Dataset.new({EX.S, EX.p(), EX.O, EX.Graph}),
               on_named_graphs: :merge
             ) == {:ok, "encoded"}

      assert encoded_data() == Graph.new(@triple)
    end

    test "a list of statements becomes a graph" do
      assert GraphFormat.write_string([@triple, @other_triple]) == {:ok, "encoded"}
      assert encoded_data() == Graph.new([@triple, @other_triple])

      assert GraphFormat.write_string([]) == {:ok, "encoded"}
      assert encoded_data() == Graph.new()
    end

    test "a list with quads is treated like a dataset" do
      quads = [@triple, {EX.S2, EX.p(), EX.O2, EX.Graph}]

      assert GraphFormat.write_string(quads) ==
               {:error, %NamedGraphsUnsupportedError{format: GraphFormat}}

      assert GraphFormat.write_string(quads, on_named_graphs: :merge) == {:ok, "encoded"}
      assert encoded_data() == Graph.new([@triple, @other_triple])
    end

    test "a stream of statements becomes a graph" do
      assert [@triple, @other_triple, @triple]
             |> Stream.map(& &1)
             |> GraphFormat.write_string() == {:ok, "encoded"}

      assert encoded_data() == Graph.new([@triple, @other_triple])

      assert MapSet.new([@triple]) |> GraphFormat.write_string() == {:ok, "encoded"}
      assert encoded_data() == Graph.new(@triple)
    end

    test "another RDF.Data.Source is materialized" do
      assert GraphFormat.write_string(MinimalGraph.new(Graph.new(@triple), name: EX.Graph)) ==
               {:ok, "encoded"}

      assert encoded_data() == Graph.new(@triple, name: EX.Graph)

      assert GraphFormat.write_string(
               MinimalDescription.new(EX.S, Description.new(EX.S, init: @triple))
             ) ==
               {:ok, "encoded"}

      assert encoded_data() == Graph.new(@triple)

      assert GraphFormat.write_string(MinimalDataset.new(Dataset.new(@triple))) ==
               {:ok, "encoded"}

      assert encoded_data() == Graph.new(@triple)

      assert GraphFormat.write_string(
               MinimalDataset.new(Dataset.new({EX.S, EX.p(), EX.O, EX.Graph}))
             ) == {:error, %NamedGraphsUnsupportedError{format: GraphFormat}}

      assert GraphFormat.write_string(agent(Graph.new(@triple))) == {:ok, "encoded"}
      assert encoded_data() == Graph.new(@triple)
    end

    test "a named graph without statements of another RDF.Data.Source is a named graph" do
      dataset = agent(Dataset.new(@triple) |> Dataset.add(Graph.new(name: EX.Graph)))

      assert GraphFormat.write_string(dataset) ==
               {:error, %NamedGraphsUnsupportedError{format: GraphFormat}}

      assert GraphFormat.write_string(dataset, on_named_graphs: :merge) == {:ok, "encoded"}
      assert encoded_data() == Graph.new(@triple)
    end

    test "other data raises" do
      error = ~r/expected an RDF.Data.Source, or a list or stream of statements/

      assert_raise ArgumentError, error, fn -> GraphFormat.write_string(@triple) end
      assert_raise ArgumentError, error, fn -> GraphFormat.write_file(%{}, "foo") end
      assert_raise ArgumentError, error, fn -> StatementsGraphFormat.write_string(%{}) end
      assert_raise ArgumentError, error, fn -> StatementsGraphFormat.write_stream(:foo) end
      assert_raise ArgumentError, error, fn -> StatementsGraphFormat.write_string(%URI{}) end
    end
  end

  describe "data given to an encoder of statements of a graph format" do
    test "a graph or description is passed as it is, a dataset becomes a graph" do
      graph = Graph.new([@triple, @other_triple], name: EX.Graph, prefixes: [ex: EX])

      assert StatementsGraphFormat.write_string(graph) == {:ok, "encoded"}
      assert encoded_data() == graph

      description = Description.new(EX.S, init: @triple)

      assert StatementsGraphFormat.write_string(description) == {:ok, "encoded"}
      assert encoded_data() == description

      assert StatementsGraphFormat.write_string(Dataset.new(@triple)) == {:ok, "encoded"}
      assert encoded_data() == Graph.new(@triple)

      dataset = Dataset.new([@triple, @quad])

      assert StatementsGraphFormat.write_string(dataset) ==
               {:error, %NamedGraphsUnsupportedError{format: StatementsGraphFormat}}

      assert StatementsGraphFormat.write_string(dataset, on_named_graphs: :merge) ==
               {:ok, "encoded"}

      assert encoded_data() == Graph.new([@triple, @other_triple])

      assert StatementsGraphFormat.write_string(Dataset.new(@quad), on_named_graphs: :merge) ==
               {:ok, "encoded"}

      assert encoded_data() == Graph.new(@other_triple)
    end

    test "the triples of a list are passed unchanged, in their order and with their duplicates" do
      statements = [@other_triple, @triple, @other_triple]

      assert StatementsGraphFormat.write_string(statements) == {:ok, "encoded"}
      assert encoded_data() == statements

      assert StatementsGraphFormat.write_string([]) == {:ok, "encoded"}
      assert encoded_data() == []
    end

    test "quads of the default graph in a list become triples" do
      {s, p, o} = @statement

      assert StatementsGraphFormat.write_string([{s, p, o, nil}, @other_statement]) ==
               {:ok, "encoded"}

      assert encoded_data() == [@statement, @other_statement]
    end

    test "quads of a named graph in a list are an error by default" do
      error = {:error, %NamedGraphsUnsupportedError{format: StatementsGraphFormat}}

      assert StatementsGraphFormat.write_string([@statement, @quad]) == error
      assert StatementsGraphFormat.write_file([@statement, @quad], "foo") == error

      assert_raise NamedGraphsUnsupportedError, fn ->
        StatementsGraphFormat.write_string!([@statement, @quad])
      end

      assert_raise NamedGraphsUnsupportedError, fn ->
        StatementsGraphFormat.write_stream([@statement, @quad])
      end

      refute_received {:encode, _, _}
    end

    test "quads of a named graph in a list become triples with `on_named_graphs: :merge`" do
      assert StatementsGraphFormat.write_string([@other_statement, @statement, @quad],
               on_named_graphs: :merge
             ) == {:ok, "encoded"}

      assert encoded_data() == [@other_statement, @statement, @other_statement]
    end

    test "a stream of statements is passed lazily" do
      assert [@other_statement, @statement, @other_statement]
             |> Stream.map(& &1)
             |> StatementsGraphFormat.write_string() == {:ok, "encoded"}

      assert encoded_data() == [@other_statement, @statement, @other_statement]

      assert [@statement]
             |> Stream.cycle()
             |> StatementsGraphFormat.write_stream()
             |> Enum.take(2) == [{:encoded, @statement}, {:encoded, @statement}]

      assert MapSet.new([@statement]) |> StatementsGraphFormat.write_string() ==
               {:ok, "encoded"}

      assert encoded_data() == [@statement]
    end

    test "the statements of a stream are handled while it is consumed" do
      {s, p, o} = @statement
      stream = Stream.map([{s, p, o, nil}, @quad], & &1)

      assert StatementsGraphFormat.write_string(stream) ==
               {:error, %NamedGraphsUnsupportedError{format: StatementsGraphFormat}}

      assert_raise NamedGraphsUnsupportedError, fn ->
        StatementsGraphFormat.write_string!(stream)
      end

      encoded = StatementsGraphFormat.write_stream(stream)

      assert Enum.take(encoded, 1) == [{:encoded, @statement}]
      assert_raise NamedGraphsUnsupportedError, fn -> Enum.to_list(encoded) end

      assert stream
             |> StatementsGraphFormat.write_stream(on_named_graphs: :merge)
             |> Enum.to_list() == [{:encoded, @statement}, {:encoded, @other_statement}]
    end

    test "another RDF.Data.Source is enumerated" do
      graph = Graph.new([@triple, @other_triple])

      assert StatementsGraphFormat.write_string(MinimalGraph.new(graph, name: EX.Graph)) ==
               {:ok, "encoded"}

      assert encoded_data() == Graph.triples(graph)

      assert StatementsGraphFormat.write_string(
               MinimalDescription.new(EX.S, Description.new(EX.S, init: @triple))
             ) == {:ok, "encoded"}

      assert encoded_data() == [@statement]

      assert StatementsGraphFormat.write_string(MinimalDataset.new(Dataset.new(graph))) ==
               {:ok, "encoded"}

      assert encoded_data() == Graph.triples(graph)

      assert graph
             |> MinimalGraph.new()
             |> StatementsGraphFormat.write_stream()
             |> Enum.take(1) == [{:encoded, hd(Graph.triples(graph))}]
    end

    test "another RDF.Data.Source with named graphs becomes a graph" do
      dataset = MinimalDataset.new(Dataset.new([@triple, @quad, {EX.S, EX.p(), EX.O, EX.Graph}]))

      assert StatementsGraphFormat.write_string(dataset) ==
               {:error, %NamedGraphsUnsupportedError{format: StatementsGraphFormat}}

      assert StatementsGraphFormat.write_string(dataset, on_named_graphs: :merge) ==
               {:ok, "encoded"}

      assert encoded_data() == Graph.new([@triple, @other_triple])
    end

    test "a named graph without statements of another RDF.Data.Source is a named graph" do
      dataset = agent(Dataset.new(@triple) |> Dataset.add(Graph.new(name: EX.Graph)))

      assert StatementsGraphFormat.write_string(dataset) ==
               {:error, %NamedGraphsUnsupportedError{format: StatementsGraphFormat}}

      assert StatementsGraphFormat.write_string(dataset, on_named_graphs: :merge) ==
               {:ok, "encoded"}

      assert encoded_data() == Graph.new(@triple)
    end

    test "something else than a statement raises" do
      error = ~r/:foo can not be serialized: expected a triple or quad/

      assert_raise ArgumentError, error, fn ->
        StatementsGraphFormat.write_string([@statement, :foo])
      end

      assert_raise ArgumentError, error, fn ->
        StatementsGraphFormat.write_string(Stream.map([@statement, :foo], & &1))
      end

      encoded = StatementsGraphFormat.write_stream(Stream.map([@statement, :foo], & &1))

      assert_raise ArgumentError, error, fn -> Enum.to_list(encoded) end

      refute_received {:encode, _, _}
    end
  end

  describe "data given to the encoder of a dataset format" do
    test "a dataset is passed as it is" do
      dataset = Dataset.new([@triple, {EX.S2, EX.p(), EX.O2, EX.Graph}], name: EX.Dataset)

      assert DatasetFormat.write_string(dataset) == {:ok, "encoded"}
      assert encoded_data() == dataset

      assert DatasetFormat.write_string(dataset, default_graph_name: EX.Other) == {:ok, "encoded"}
      assert encoded_data() == dataset
    end

    test "a graph becomes a graph of a dataset under its name" do
      assert DatasetFormat.write_string(Graph.new(@triple)) == {:ok, "encoded"}
      assert encoded_data() == Dataset.new(@triple)

      graph = Graph.new(@triple, name: EX.Graph, prefixes: [ex: EX])

      assert DatasetFormat.write_string(graph) == {:ok, "encoded"}
      assert encoded_data() == Dataset.new(graph)
    end

    test "a graph with the :default_graph_name option" do
      graph = Graph.new(@triple, name: EX.Graph, prefixes: [ex: EX])

      assert DatasetFormat.write_string(graph, default_graph_name: EX.Other) == {:ok, "encoded"}
      assert encoded_data() == Dataset.new(Graph.change_name(graph, EX.Other))

      assert DatasetFormat.write_string(graph, default_graph_name: nil) == {:ok, "encoded"}
      assert encoded_data() == Dataset.new(Graph.change_name(graph, nil))
    end

    test "a description becomes a description of the default graph" do
      assert DatasetFormat.write_string(Description.new(EX.S, init: @triple)) == {:ok, "encoded"}
      assert encoded_data() == Dataset.new(@triple)
    end

    test "a description with the :default_graph_name option" do
      assert DatasetFormat.write_string(Description.new(EX.S, init: @triple),
               default_graph_name: EX.Graph
             ) == {:ok, "encoded"}

      assert encoded_data() == Dataset.new({EX.S, EX.p(), EX.O, EX.Graph})
    end

    test "a list of statements becomes a dataset" do
      statements = [@triple, {EX.S2, EX.p(), EX.O2, EX.Graph}]

      assert DatasetFormat.write_string(statements) == {:ok, "encoded"}
      assert encoded_data() == Dataset.new(statements)

      assert DatasetFormat.write_string(statements, default_graph_name: EX.Other) ==
               {:ok, "encoded"}

      assert encoded_data() ==
               Dataset.new([{EX.S, EX.p(), EX.O, EX.Other}, {EX.S2, EX.p(), EX.O2, EX.Graph}])
    end

    test "another RDF.Data.Source is materialized" do
      assert DatasetFormat.write_string(MinimalGraph.new(Graph.new(@triple), name: EX.Graph)) ==
               {:ok, "encoded"}

      assert encoded_data() == Dataset.new({EX.S, EX.p(), EX.O, EX.Graph})

      dataset = Dataset.new([@triple, {EX.S2, EX.p(), EX.O2, EX.Graph}])

      assert DatasetFormat.write_string(MinimalDataset.new(dataset)) == {:ok, "encoded"}
      assert encoded_data() == dataset
    end

    test "a named graph without statements of another RDF.Data.Source is kept" do
      dataset =
        Dataset.new([@triple, {EX.S2, EX.p(), EX.O2, EX.Graph}])
        |> Dataset.add(Graph.new(name: EX.Empty))

      assert DatasetFormat.write_string(agent(dataset)) == {:ok, "encoded"}
      assert encoded_data() == dataset
    end
  end

  describe "data given to an encoder of statements of a dataset format" do
    test "a dataset is passed as it is, a graph or description becomes a dataset" do
      dataset = Dataset.new([@triple, @quad], name: EX.Dataset)

      assert StatementsDatasetFormat.write_string(dataset) == {:ok, "encoded"}
      assert encoded_data() == dataset

      graph = Graph.new(@triple, name: EX.Graph, prefixes: [ex: EX])

      assert StatementsDatasetFormat.write_string(graph) == {:ok, "encoded"}
      assert encoded_data() == Dataset.new(graph)

      assert StatementsDatasetFormat.write_string(graph, default_graph_name: EX.Other) ==
               {:ok, "encoded"}

      assert encoded_data() == Dataset.new(Graph.change_name(graph, EX.Other))

      assert StatementsDatasetFormat.write_string(Description.new(EX.S, init: @triple),
               default_graph_name: EX.Graph
             ) == {:ok, "encoded"}

      assert encoded_data() == Dataset.new({EX.S, EX.p(), EX.O, EX.Graph})
    end

    test "the statements of a list are passed in their order and with their duplicates" do
      statements = [@quad, @statement, @quad]

      assert StatementsDatasetFormat.write_string(statements) == {:ok, "encoded"}
      assert encoded_data() == statements
    end

    test "the triples of a list with the :default_graph_name option" do
      assert StatementsDatasetFormat.write_string([@quad, @statement],
               default_graph_name: EX.Other
             ) == {:ok, "encoded"}

      assert encoded_data() == [@quad, RDF.quad({EX.S, EX.p(), EX.O, EX.Other})]

      assert StatementsDatasetFormat.write_string([@quad, @statement], default_graph_name: nil) ==
               {:ok, "encoded"}

      assert encoded_data() == [@quad, @statement]
    end

    test "a stream of statements is passed lazily" do
      assert [@quad, @statement, @quad]
             |> Stream.map(& &1)
             |> StatementsDatasetFormat.write_string() == {:ok, "encoded"}

      assert encoded_data() == [@quad, @statement, @quad]

      assert [@statement]
             |> Stream.cycle()
             |> StatementsDatasetFormat.write_stream(default_graph_name: EX.Other)
             |> Enum.take(2) ==
               List.duplicate({:encoded, RDF.quad({EX.S, EX.p(), EX.O, EX.Other})}, 2)
    end

    test "another RDF.Data.Source is enumerated" do
      graph = MinimalGraph.new(Graph.new(@triple), name: EX.Graph)

      assert StatementsDatasetFormat.write_string(graph) == {:ok, "encoded"}
      assert encoded_data() == [RDF.quad({EX.S, EX.p(), EX.O, EX.Graph})]

      assert StatementsDatasetFormat.write_string(graph, default_graph_name: EX.Other) ==
               {:ok, "encoded"}

      assert encoded_data() == [RDF.quad({EX.S, EX.p(), EX.O, EX.Other})]

      assert StatementsDatasetFormat.write_string(graph, default_graph_name: nil) ==
               {:ok, "encoded"}

      assert encoded_data() == [@statement]

      assert StatementsDatasetFormat.write_string(MinimalGraph.new(Graph.new(@triple))) ==
               {:ok, "encoded"}

      assert encoded_data() == [@statement]

      dataset = Dataset.new([@triple, @quad])

      assert StatementsDatasetFormat.write_string(MinimalDataset.new(dataset)) ==
               {:ok, "encoded"}

      assert encoded_data() == Enum.to_list(dataset)
    end

    test "something else than a statement raises" do
      assert_raise ArgumentError, ~r/:foo can not be serialized: expected a triple or quad/, fn ->
        StatementsDatasetFormat.write_string([@statement, :foo])
      end

      assert_raise ArgumentError, ~r/expected a triple or quad/, fn ->
        StatementsDatasetFormat.write_string([{EX.S, EX.p()}], default_graph_name: EX.Graph)
      end

      refute_received {:encode, _, _}
    end
  end

  describe "quoted triples in the data for a format without RDF-star support" do
    test "are an error" do
      assert GraphFormat.write_string(graph_with_annotation()) ==
               {:error, %RDFStarUnsupportedError{format: GraphFormat}}

      assert DatasetFormat.write_file(dataset_with_annotation(), "foo") ==
               {:error, %RDFStarUnsupportedError{format: DatasetFormat}}

      assert_raise RDFStarUnsupportedError, fn ->
        GraphFormat.write_string!(graph_with_annotation())
      end

      assert_raise RDFStarUnsupportedError, fn ->
        GraphFormat.write_stream(graph_with_annotation())
      end

      refute_received {:encode, _, _}
    end

    test "are an error in a list, a stream or another RDF.Data.Source for an encoder of statements" do
      error = {:error, %RDFStarUnsupportedError{format: StatementsGraphFormat}}
      statements = [@statement, star_statement()]

      assert StatementsGraphFormat.write_string(statements) == error
      assert StatementsGraphFormat.write_string(Stream.map(statements, & &1)) == error

      assert StatementsGraphFormat.write_string(MinimalGraph.new(graph_with_annotation())) ==
               error

      {s, p, o} = star_statement()

      assert StatementsDatasetFormat.write_string([{s, p, o, RDF.iri(EX.Graph)}]) ==
               {:error, %RDFStarUnsupportedError{format: StatementsDatasetFormat}}

      assert_raise RDFStarUnsupportedError, fn ->
        StatementsGraphFormat.write_stream(statements)
      end

      encoded = StatementsGraphFormat.write_stream(Stream.map(statements, & &1))

      assert Enum.take(encoded, 1) == [{:encoded, @statement}]
      assert_raise RDFStarUnsupportedError, fn -> Enum.to_list(encoded) end

      refute_received {:encode, _, _}

      assert StatementsGraphFormat.write_string(statements, rdf_star: false) == {:ok, "encoded"}
      assert_received {:encode, ^statements, [rdf_star: false]}

      assert statements
             |> Stream.map(& &1)
             |> StatementsGraphFormat.write_stream(rdf_star: false)
             |> Enum.to_list() == Enum.map(statements, &{:encoded, &1})
    end

    test "are not looked for with `rdf_star: false`" do
      assert GraphFormat.write_string(graph_with_annotation(), rdf_star: false) ==
               {:ok, "encoded"}

      assert_received {:encode, data, [rdf_star: false]}
      assert data == graph_with_annotation()
    end

    test "formats with RDF-star support encode them" do
      assert StreamingFormat.write_string(graph_with_annotation()) == {:ok, "encoded"}
      assert encoded_data() == graph_with_annotation()
    end
  end

  describe "options" do
    test "an option of another write function raises" do
      assert_raise NimbleOptions.ValidationError, ~r/unknown options \[:mode\]/, fn ->
        NTriples.write_string(Graph.new(@triple), mode: :iodata)
      end
    end

    test "an invalid value raises" do
      assert_raise NimbleOptions.ValidationError, ~r/invalid value for :indent option/, fn ->
        Turtle.write_string(Graph.new(@triple), indent: "two")
      end

      assert_raise NimbleOptions.ValidationError,
                   ~r/invalid value for :on_named_graphs option/,
                   fn -> Turtle.write_string(Graph.new(@triple), on_named_graphs: :drop) end

      assert_raise NimbleOptions.ValidationError, ~r/invalid value for :stream option/, fn ->
        NTriples.write_file(Graph.new(@triple), "foo", stream: :yes)
      end
    end

    test "the error for an unknown option names the options of the writer and of the encoder" do
      error =
        assert_raise NimbleOptions.ValidationError, fn ->
          StreamingFormat.write_file(Graph.new(@triple), "foo", forse: true)
        end

      assert Exception.message(error) ==
               "unknown options [:forse], valid options are: [:on_named_graphs, " <>
                 ":default_graph_name, :rdf_star, :stream, :gzip, :force, :file_mode, :whole, :other]"

      error =
        assert_raise NimbleOptions.ValidationError, fn ->
          Turtle.write_string(Graph.new(@triple), force: true)
        end

      assert Exception.message(error) =~
               "unknown options [:force], valid options are: [:on_named_graphs, " <>
                 ":default_graph_name, :rdf_star, :content, :prefixes, "
    end

    test "an option which is given more than once raises" do
      message =
        "duplicate options [:other]: an option must be given only once; " <>
          "set an option of a keyword list with Keyword.put/3 or Keyword.put_new/3"

      assert_raise NimbleOptions.ValidationError, message, fn ->
        StreamingFormat.write_string(Graph.new(@triple), other: 1, whole: true, other: 2)
      end

      assert_raise NimbleOptions.ValidationError, ~r/^duplicate options \[:force\]: /, fn ->
        StreamingFormat.write_file(Graph.new(@triple), "foo", force: true, force: true)
      end

      assert_raise NimbleOptions.ValidationError,
                   ~r/^duplicate options \[:other, :force\]: /,
                   fn ->
                     StreamingFormat.write_file(Graph.new(@triple), "foo",
                       other: 1,
                       force: true,
                       other: 2,
                       force: false,
                       other: 3
                     )
                   end
    end

    test "an unknown option and an invalid value are reported before a duplicate" do
      assert_raise NimbleOptions.ValidationError, ~r/^unknown options \[:unknown\]/, fn ->
        StreamingFormat.write_string(Graph.new(@triple), other: 1, other: 2, unknown: 1)
      end

      assert_raise NimbleOptions.ValidationError, ~r/invalid value for :other option/, fn ->
        StreamingFormat.write_string(Graph.new(@triple), other: "one", other: 2)
      end
    end

    test "all options are passed to an encoder which doesn't declare its options" do
      assert GraphFormat.write_string(Graph.new(@triple), foo: 1) == {:ok, "encoded"}
      assert_received {:encode, _, [foo: 1]}

      assert GraphFormat.write_string(Graph.new(@triple), foo: 1, foo: 2) == {:ok, "encoded"}
      assert_received {:encode, _, [foo: 1, foo: 2]}
    end

    test "the options of the writer are validated for an encoder which doesn't declare its options" do
      assert_raise NimbleOptions.ValidationError, ~r/invalid value for :stream option/, fn ->
        GraphFormat.write_file(Graph.new(@triple), "foo", stream: :yes, foo: 1)
      end

      assert_raise NimbleOptions.ValidationError, ~r/^duplicate options \[:force\]: /, fn ->
        GraphFormat.write_file(Graph.new(@triple), "foo", force: true, foo: 1, force: true)
      end
    end

    test "the options of the writer are not passed to the encoder", context do
      file = Path.join(context.tmp_dir, "data.test")

      assert GraphFormat.write_file(Dataset.new(@triple), file,
               on_named_graphs: :merge,
               default_graph_name: EX.Graph,
               stream: false,
               gzip: false,
               force: true,
               foo: 1
             ) == :ok

      assert_received {:encode, _, [foo: 1]}
    end
  end

  describe "errors of the encoder" do
    setup do
      {:ok, error: %EncodeError{format: FailingStreamFormat, description: "failed"}}
    end

    test "an EncodeError is returned with and without a stream", context do
      opts = [error: context.error]

      assert FailingStreamFormat.write_string(RDF.graph(), opts) == {:error, context.error}

      for {stream, content} <- [
            {nil, {:ok, "first"}},
            {true, {:ok, "first"}},
            {:string, {:ok, "first"}},
            {false, {:error, :enoent}}
          ] do
        file = Path.join(context.tmp_dir, "data-#{stream}.test")

        assert FailingStreamFormat.write_file(RDF.graph(), file, [stream: stream] ++ opts) ==
                 {:error, context.error}

        assert File.read(file) == content
      end
    end

    test "an EncodeError is raised by the bang functions and in a stream", context do
      opts = [error: context.error]
      message = "failing_stream encode error: failed"

      assert_raise EncodeError, message, fn ->
        FailingStreamFormat.write_string!(RDF.graph(), opts)
      end

      for stream <- [nil, true, false] do
        file = Path.join(context.tmp_dir, "data-#{stream}.test")

        assert_raise EncodeError, message, fn ->
          FailingStreamFormat.write_file!(RDF.graph(), file, [stream: stream] ++ opts)
        end
      end

      stream = FailingStreamFormat.write_stream(RDF.graph(), opts)
      assert Enum.take(stream, 1) == ["first"]
      assert_raise EncodeError, message, fn -> Stream.run(stream) end
    end

    test "an EncodeError before there is a stream leaves the file untouched", context do
      opts = [error: context.error, eager: true, force: true]
      new = Path.join(context.tmp_dir, "new.test")
      existing = Path.join(context.tmp_dir, "existing.test")
      File.write!(existing, "existing")

      for file <- [new, existing] do
        assert FailingStreamFormat.write_file(RDF.graph(), file, opts) ==
                 {:error, context.error}

        assert_raise EncodeError, fn ->
          FailingStreamFormat.write_file!(RDF.graph(), file, opts)
        end
      end

      refute File.exists?(new)
      assert File.read!(existing) == "existing"
    end

    test "another exception in a stream is raised", context do
      opts = [error: %RuntimeError{message: "a bug"}]

      for fun <- [:write_file, :write_file!] do
        file = Path.join(context.tmp_dir, "#{fun}.test")

        assert_raise RuntimeError, "a bug", fn ->
          apply(FailingStreamFormat, fun, [RDF.graph(), file, opts])
        end
      end
    end
  end

  describe "write_stream/2" do
    test "passes the coerced data and the :mode to the encoder" do
      assert GraphFormat.write_stream(Description.new(EX.S, init: @triple)) == ["encoded"]
      assert_received {:stream, data, []}
      assert data == Graph.new(@triple)

      assert GraphFormat.write_stream(Graph.new(@triple), mode: :iodata, foo: 1) == ["encoded"]
      assert_received {:stream, _, opts}
      assert Keyword.equal?(opts, mode: :iodata, foo: 1)
    end

    test "an option which needs the whole document raises" do
      error = "Test Streaming Format does not support writing to streams with the :whole option"

      assert_raise UnsupportedCapabilityError, error, fn ->
        StreamingFormat.write_stream(Graph.new(@triple), whole: true)
      end

      assert StreamingFormat.write_stream(Graph.new(@triple), whole: false) == ["encoded"]
    end
  end

  describe "write_file/3" do
    test "a format which prefers streaming is written through a stream by default", context do
      file = Path.join(context.tmp_dir, "data.test")

      assert StreamingFormat.write_file(Graph.new(@triple), file) == :ok
      assert_received {:stream, _, [mode: :iodata]}
      assert File.read!(file) == "encoded"

      assert StreamingFormat.write_file(Graph.new(@triple), file, force: true, other: 1) == :ok
      assert_received {:stream, _, opts}
      assert Keyword.equal?(opts, mode: :iodata, other: 1)

      assert StreamingFormat.write_file(Graph.new(@triple), file, force: true, stream: :string) ==
               :ok

      assert_received {:stream, _, [mode: :string]}

      assert StreamingFormat.write_file(Graph.new(@triple), file, force: true, stream: false) ==
               :ok

      assert_received {:encode, _, []}
    end

    test "an option which needs the whole document turns the streaming default off", context do
      file = Path.join(context.tmp_dir, "data.test")

      assert StreamingFormat.write_file(Graph.new(@triple), file, whole: true) == :ok
      assert_received {:encode, _, [whole: true]}

      assert StreamingFormat.write_file(Graph.new(@triple), file, whole: false, force: true) ==
               :ok

      assert_received {:stream, _, _}
    end

    test "an option which needs the whole document is an error when a stream is demanded",
         context do
      file = Path.join(context.tmp_dir, "data.test")

      assert StreamingFormat.write_file(Graph.new(@triple), file, stream: true, whole: true) ==
               {:error,
                %UnsupportedCapabilityError{
                  format: StreamingFormat,
                  capability: :write_stream,
                  option: :whole
                }}

      refute File.exists?(file)
    end

    test "a format which doesn't prefer streaming is written through a stream on demand only",
         context do
      file = Path.join(context.tmp_dir, "data.test")

      assert GraphFormat.write_file(Graph.new(@triple), file) == :ok
      assert_received {:encode, _, []}

      assert GraphFormat.write_file(Graph.new(@triple), file, force: true, stream: true) == :ok
      assert_received {:stream, _, [mode: :iodata]}
    end

    test "a format without streaming answers the demand for a stream with an error", context do
      file = Path.join(context.tmp_dir, "data.ttl")

      assert Turtle.write_file(Graph.new(@triple), file, stream: true) ==
               {:error, %UnsupportedCapabilityError{format: Turtle, capability: :write_stream}}

      refute File.exists?(file)
    end

    test "the statements of a stream are checked while they are written, those of a list before",
         context do
      file = Path.join(context.tmp_dir, "stream.nt")

      assert [@statement, @quad]
             |> Stream.map(& &1)
             |> NTriples.write_file(file) ==
               {:error, %NamedGraphsUnsupportedError{format: NTriples}}

      assert File.read!(file) == @ntriple

      file = Path.join(context.tmp_dir, "list.nt")

      assert NTriples.write_file([@statement, @quad], file) ==
               {:error, %NamedGraphsUnsupportedError{format: NTriples}}

      refute File.exists?(file)
    end

    test "a file written through a stream has the content of the encoded string", context do
      file = Path.join(context.tmp_dir, "data.nt")

      for count <- [0, 1, 2_000], stream <- [:iodata, :string] do
        statements = numbered_statements(count)
        encoded = NTriples.write_string!(statements)

        assert NTriples.write_file(statements, file, stream: stream, force: true) == :ok
        assert File.read!(file) == encoded

        assert NTriples.write_file(statements, file, stream: stream, force: true, gzip: true) ==
                 :ok

        assert file |> File.read!() |> :zlib.gunzip() == encoded
      end
    end

    test "a file contains everything the stream emitted before it raised", context do
      statements = numbered_statements(2_000)
      file = Path.join(context.tmp_dir, "data.nt")

      assert_raise RuntimeError, "source failed", fn ->
        statements
        |> Stream.concat(Stream.map([1], fn _ -> raise "source failed" end))
        |> NTriples.write_file(file)
      end

      assert File.read!(file) == NTriples.write_string!(statements)
    end

    test "an encoding in the :file_mode", context do
      file = Path.join(context.tmp_dir, "data.nt")
      graph = Graph.new({EX.S, EX.p(), "café"})
      encoded = NTriples.write_string!(graph)

      for stream <- [false, :iodata, :string] do
        opts = [stream: stream, force: true]

        for utf8 <- [:utf8, {:encoding, :utf8}] do
          assert NTriples.write_file(graph, file, [file_mode: [:write, utf8]] ++ opts) == :ok
          assert File.read!(file) == encoded
        end

        latin1 = [file_mode: [:write, encoding: :latin1]] ++ opts

        assert NTriples.write_file(graph, file, latin1) == :ok
        assert File.read!(file) == :unicode.characters_to_binary(encoded, :utf8, :latin1)

        assert NTriples.write_file(Graph.new({EX.S, EX.p(), "☃"}), file, latin1) ==
                 {:error,
                  %File.Error{reason: :no_translation, action: "write to file", path: file}}
      end

      # the numbers in the iodata of an encoder are bytes, not characters
      latin1 = [file_mode: [:write, encoding: :latin1]]
      assert BytesFormat.write_file(graph, file, latin1) == :ok
      assert File.read!(file) == :unicode.characters_to_binary(encoded, :utf8, :latin1)
    end

    test "an invalid encoding in the :file_mode leaves an existing file untouched", context do
      file = Path.join(context.tmp_dir, "data.nt")
      File.write!(file, "existing")

      for stream <- [true, false] do
        opts = [stream: stream, file_mode: [:write, encoding: :invalid]]

        assert NTriples.write_file(Graph.new(@triple), file, opts) ==
                 {:error, %File.Error{reason: :badarg, action: "write to file", path: file}}

        assert File.read!(file) == "existing"
      end
    end

    test "a file opened with :read and :write is truncated through a stream only", context do
      file = Path.join(context.tmp_dir, "data.nt")
      File.write!(file, @ntriple <> "existing")
      opts = [file_mode: [:read, :write]]

      assert NTriples.write_file(Graph.new(@triple), file, [stream: false] ++ opts) == :ok
      assert File.read!(file) == @ntriple <> "existing"

      assert NTriples.write_file(Graph.new(@triple), file, [stream: true] ++ opts) == :ok
      assert File.read!(file) == @ntriple
    end

    test "errors of the encoder are returned", context do
      file = Path.join(context.tmp_dir, "data.test")

      assert FailingFormat.write_file(RDF.graph(), file) == {:error, %FailingFormat.Error{}}
      refute File.exists?(file)
    end

    test "errors of the file system are returned as File.Error", context do
      missing_dir = Path.join([context.tmp_dir, "missing", "data.ttl"])

      assert Turtle.write_file(Graph.new(@triple), missing_dir) ==
               {:error, %File.Error{reason: :enoent, action: "write to file", path: missing_dir}}

      missing_dir = Path.join([context.tmp_dir, "missing", "data.nt"])

      assert NTriples.write_file(Graph.new(@triple), missing_dir) ==
               {:error, %File.Error{reason: :enoent, action: "write to file", path: missing_dir}}

      existing = Path.join(context.tmp_dir, "data.ttl")
      File.write!(existing, "")

      assert Turtle.write_file(Graph.new(@triple), existing) ==
               {:error, %File.Error{reason: :eexist, action: "write to file", path: existing}}

      existing = Path.join(context.tmp_dir, "data.nt")
      File.write!(existing, "")

      assert NTriples.write_file(Graph.new(@triple), existing) ==
               {:error, %File.Error{reason: :eexist, action: "write to file", path: existing}}
    end

    test "errors while the file is written or closed are returned as File.Error", context do
      peer = start_peer_with_file_size_limit()

      statements = numbered_statements(50)

      for {name, statements, opts} <- [
            {"last-block.nt", statements, []},
            # the first failed write ends the consumption of the stream
            {"endless.nt", Stream.cycle(statements), []},
            # the delayed data is written when the file is closed
            {"close.nt", statements, [file_mode: [:write, {:delayed_write, 100_000, 60_000}]]},
            {"string.nt", statements, [stream: false]}
          ] do
        file = Path.join(context.tmp_dir, name)
        error = %File.Error{reason: :efbig, action: "write to file", path: file}
        args = [statements, file, [force: true] ++ opts]

        assert {name, :peer.call(peer, NTriples, :write_file, args)} == {name, {:error, error}}

        assert {name, catch_error(:peer.call(peer, NTriples, :write_file!, args))} ==
                 {name, error}
      end
    end

    test "an error of the file doesn't replace the exception of a stream", context do
      peer = start_peer_with_file_size_limit()
      file = Path.join(context.tmp_dir, "data.nt")

      # an external function, since the other VM doesn't have the functions of this module
      failing = Stream.map([%RuntimeError{message: "source failed"}], &:erlang.error/1)
      args = [Stream.concat(numbered_statements(50), failing), file, [force: true]]

      for fun <- [:write_file, :write_file!] do
        assert_raise RuntimeError, "source failed", fn ->
          :peer.call(peer, NTriples, fun, args)
        end
      end
    end

    test "errors of the file of a stream of statements are returned", context do
      missing = Path.join(context.tmp_dir, "missing.txt")
      error = {:error, %File.Error{reason: :enoent, action: "stream", path: missing}}
      file = Path.join(context.tmp_dir, "data.nt")

      assert missing |> File.stream!() |> NTriples.write_string() == error
      assert missing |> File.stream!() |> Turtle.write_string() == error
      assert missing |> File.stream!() |> NTriples.write_file(file) == error
      assert missing |> File.stream!() |> NTriples.write_file(file, stream: false) == error

      assert_raise File.Error, fn -> missing |> File.stream!() |> NTriples.write_string!() end
    end

    test ":force and :gzip", context do
      file = Path.join(context.tmp_dir, "data.nt.gz")
      File.write!(file, "")

      assert NTriples.write_file(Graph.new(@triple), file, force: true, gzip: true) == :ok
      assert file |> File.read!() |> :zlib.gunzip() == @ntriple

      assert NTriples.write_file(Graph.new(@triple), file, force: true, gzip: true, stream: false) ==
               :ok

      assert file |> File.read!() |> :zlib.gunzip() == @ntriple
    end
  end

  describe "write_file!/3" do
    test "behaves like write_file/3 regarding streaming", context do
      file = Path.join(context.tmp_dir, "data.test")

      assert StreamingFormat.write_file!(Graph.new(@triple), file) == :ok
      assert_received {:stream, _, [mode: :iodata]}

      assert StreamingFormat.write_file!(Graph.new(@triple), file, whole: true, force: true) ==
               :ok

      assert_received {:encode, _, [whole: true]}

      assert GraphFormat.write_file!(Graph.new(@triple), file, force: true) == :ok
      assert_received {:encode, _, []}

      assert_raise UnsupportedCapabilityError, fn ->
        StreamingFormat.write_file!(Graph.new(@triple), file, stream: true, whole: true)
      end

      assert_raise UnsupportedCapabilityError, fn ->
        Turtle.write_file!(Graph.new(@triple), file, stream: true)
      end
    end

    test "raises the errors write_file/3 returns", context do
      assert_raise FailingFormat.Error, "encoding failed", fn ->
        FailingFormat.write_file!(RDF.graph(), Path.join(context.tmp_dir, "data.test"))
      end

      assert_raise File.Error, ~r/could not write to file/, fn ->
        Turtle.write_file!(Graph.new(@triple), Path.join([context.tmp_dir, "missing", "d.ttl"]))
      end

      assert_raise File.Error, ~r/could not write to file/, fn ->
        NTriples.write_file!(Graph.new(@triple), Path.join([context.tmp_dir, "missing", "d.nt"]))
      end
    end
  end
end
