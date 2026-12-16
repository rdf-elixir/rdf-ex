defmodule RDF.SerializationTest do
  use RDF.Test.Case

  doctest RDF.Serialization

  alias RDF.{Serialization, NTriples}
  alias RDF.Test.{CollidingFormat, RegisteredFormat}

  alias RDF.Serialization.{
    EncodingError,
    ParseError,
    UnknownFormatError,
    UnsupportedCapabilityError
  }

  @example_graph Graph.new([{EX.S, RDF.type(), EX.O}], prefixes: %{"" => EX})
  @example_ntriples_file "test/data/serialization_test_graph.nt"
  @example_turtle_file "test/data/serialization_test_graph.ttl"
  @example_turtle_string """
  @prefix : <#{to_string(EX.__base_iri__())}> .

  :S
      a :O .
  """
  @example_ntriples_string """
  <#{IRI.to_string(EX.S)}> <#{IRI.to_string(RDF.type())}> <#{IRI.to_string(EX.O)}> .
  """

  defmodule AnyOptionsEncoder do
    use RDF.Serialization.Encoder, options: [*: [type: :integer]]

    @impl true
    def encode(_data, _opts \\ []), do: {:ok, ""}
  end

  defp file(name), do: System.tmp_dir!() |> Path.join(name)

  describe "read_string/2" do
    test "with correct format name" do
      assert Serialization.read_string(@example_turtle_string, format: :turtle) ==
               {:ok, @example_graph}
    end

    test "with wrong format name" do
      assert {:error, %ParseError{format: NTriples, line: 1}} =
               Serialization.read_string(@example_turtle_string, format: :ntriples)
    end

    test "with invalid format name" do
      assert {:error, %UnknownFormatError{name: :foo}} ==
               Serialization.read_string(@example_turtle_string, format: :foo)
    end

    test "with media_type" do
      assert Serialization.read_string(@example_turtle_string, media_type: "text/turtle") ==
               {:ok, @example_graph}
    end
  end

  describe "read_string!/2" do
    test "with correct format name" do
      assert Serialization.read_string!(@example_turtle_string, format: :turtle) ==
               @example_graph
    end

    test "with wrong format name" do
      assert_raise ParseError, ~r/^N-Triples parse error on line 1: /, fn ->
        Serialization.read_string!(@example_turtle_string, format: :ntriples)
      end
    end

    test "with invalid format name" do
      assert_raise UnknownFormatError, ~r/no available format for name :foo/, fn ->
        Serialization.read_string!(@example_turtle_string, format: :foo)
      end
    end

    test "with media_type" do
      assert Serialization.read_string!(@example_turtle_string, media_type: "text/turtle") ==
               @example_graph
    end
  end

  describe "read_stream/2" do
    test "with correct format name" do
      assert @example_ntriples_string
             |> string_to_stream()
             |> Serialization.read_stream(format: :ntriples) ==
               {:ok, Graph.clear_metadata(@example_graph)}
    end

    test "with wrong format name" do
      assert {:error, %ParseError{format: NTriples, line: 1}} =
               @example_turtle_string
               |> string_to_stream()
               |> Serialization.read_stream(format: :ntriples)
    end

    test "with invalid format name" do
      assert {:error, %UnknownFormatError{name: :foo}} ==
               Serialization.read_stream(@example_ntriples_string, format: :foo)
    end

    test "with media_type" do
      assert @example_ntriples_string
             |> string_to_stream()
             |> Serialization.read_stream(media_type: "application/n-triples") ==
               {:ok, Graph.clear_metadata(@example_graph)}
    end
  end

  describe "read_stream!/2" do
    test "with correct format name" do
      assert @example_ntriples_string
             |> string_to_stream()
             |> Serialization.read_stream!(format: :ntriples) ==
               Graph.clear_metadata(@example_graph)
    end

    test "with wrong format name" do
      assert_raise UnsupportedCapabilityError, fn ->
        @example_ntriples_string
        |> string_to_stream()
        |> Serialization.read_stream!(format: :turtle)
      end
    end

    test "with invalid format name" do
      assert_raise UnknownFormatError, ~r/no available format for name :foo/, fn ->
        Serialization.read_stream!(@example_ntriples_string, format: :foo)
      end
    end

    test "with media_type" do
      assert @example_ntriples_string
             |> string_to_stream()
             |> Serialization.read_stream!(media_type: "application/n-triples") ==
               Graph.clear_metadata(@example_graph)
    end
  end

  describe "read_file/2" do
    test "without arguments, i.e. via correct file extension" do
      assert Serialization.read_file(@example_turtle_file) == {:ok, @example_graph}
    end

    test "with correct format name" do
      assert Serialization.read_file(@example_turtle_file, format: :turtle) ==
               {:ok, @example_graph}
    end

    test "with wrong format name" do
      assert {:error, %ParseError{format: NTriples, line: 1}} =
               Serialization.read_file(@example_turtle_file, format: :ntriples)
    end

    test "with invalid format name, but correct file extension" do
      assert Serialization.read_file(@example_turtle_file, format: :foo) ==
               {:error, %UnknownFormatError{name: :foo}}
    end

    test "with media_type" do
      assert Serialization.read_file(@example_ntriples_file, media_type: "application/n-triples") ==
               {:ok, Graph.clear_metadata(@example_graph)}
    end

    test "with a stream mode as value of the :stream option" do
      assert Serialization.read_file(@example_ntriples_file, stream: :string) ==
               {:ok, Graph.clear_metadata(@example_graph)}

      assert Serialization.read_file(@example_ntriples_file, stream: :iodata) ==
               {:ok, Graph.clear_metadata(@example_graph)}
    end
  end

  describe "read_file!/2" do
    test "without arguments, i.e. via correct file extension" do
      assert Serialization.read_file!(@example_ntriples_file) ==
               Graph.clear_metadata(@example_graph)
    end

    test "with correct format name" do
      assert Serialization.read_file!(@example_turtle_file, format: :turtle) ==
               @example_graph
    end

    test "with wrong format name" do
      assert_raise ParseError, ~r/^N-Triples parse error on line 1: /, fn ->
        Serialization.read_file!(@example_turtle_file, format: :ntriples)
      end
    end

    test "with media_type name" do
      assert Serialization.read_file!(@example_turtle_file, media_type: "text/turtle") ==
               @example_graph
    end

    test "with a stream mode as value of the :stream option" do
      assert Serialization.read_file!(@example_ntriples_file, stream: :string) ==
               Graph.clear_metadata(@example_graph)

      assert Serialization.read_file!(@example_ntriples_file, stream: :iodata) ==
               Graph.clear_metadata(@example_graph)
    end
  end

  describe "write_string/2" do
    test "with name of available format" do
      assert Serialization.write_string(@example_graph,
               format: :turtle,
               prefixes: %{"" => EX.__base_iri__()}
             ) ==
               {:ok, @example_turtle_string}
    end

    test "with invalid format name" do
      assert Serialization.write_string(@example_graph,
               format: :foo,
               prefixes: %{"" => EX.__base_iri__()}
             ) ==
               {:error, %UnknownFormatError{name: :foo}}
    end

    test "with media type" do
      assert Serialization.write_string(@example_graph, media_type: "application/n-triples") ==
               {:ok, @example_ntriples_string}
    end
  end

  describe "write_string!/2" do
    test "with name of available format" do
      assert Serialization.write_string!(@example_graph, format: :ntriples) ==
               @example_ntriples_string
    end

    test "with invalid format name" do
      assert_raise UnknownFormatError, ~r/no available format for name :foo/, fn ->
        Serialization.write_string!(@example_graph,
          format: :foo,
          prefixes: %{"" => EX.__base_iri__()}
        )
      end
    end

    test "with media type" do
      assert Serialization.write_string!(@example_graph,
               media_type: "text/turtle",
               prefixes: %{"" => EX.__base_iri__()}
             ) ==
               @example_turtle_string
    end
  end

  describe "write_stream/2" do
    test "with name of available format" do
      assert Serialization.write_stream(@example_graph, format: :ntriples)
             |> stream_to_string() == @example_ntriples_string
    end

    test "with invalid format name" do
      assert_raise UnknownFormatError, ~r/no available format for name :foo/, fn ->
        Serialization.write_stream(@example_graph, format: :foo)
      end
    end

    test "with media type" do
      assert Serialization.write_stream(@example_graph, media_type: "application/n-triples")
             |> stream_to_string() == @example_ntriples_string
    end
  end

  describe "write_file/2" do
    test "without :format option, i.e. via file extension and with streaming" do
      file = file("write_file_test.nt")
      if File.exists?(file), do: File.rm(file)

      assert Serialization.write_file(@example_graph, file, stream: true) == :ok
      assert File.exists?(file)
      assert File.read!(file) == @example_ntriples_string
      File.rm(file)
    end

    test "with format name and without streaming" do
      file = file("write_file_test.nt")
      if File.exists?(file), do: File.rm(file)

      assert Serialization.write_file(@example_graph, file,
               format: :turtle,
               prefixes: %{"" => EX.__base_iri__()}
             ) == :ok

      assert File.exists?(file)
      assert File.read!(file) == @example_turtle_string
      File.rm(file)
    end

    test "when the file can not be written" do
      file = file("non_existing_dir/write_file_test.ttl")

      assert Serialization.write_file(@example_graph, file, format: :turtle) ==
               {:error, %File.Error{reason: :enoent, action: "write to file", path: file}}

      refute File.exists?(file)
    end

    test "when the file exists already and :force is not set" do
      file = file("write_file_test.ttl")
      File.write!(file, "")

      assert Serialization.write_file(@example_graph, file, format: :turtle) ==
               {:error, %File.Error{reason: :eexist, action: "write to file", path: file}}

      assert File.read!(file) == ""
      File.rm(file)
    end

    test "with streaming, when the file can not be written" do
      file = file("non_existing_dir/write_file_test.nt")

      assert {:error, %File.Error{reason: :enoent}} =
               Serialization.write_file(@example_graph, file, format: :ntriples, stream: true)

      refute File.exists?(file)
    end

    test "with streaming, when the file exists already and :force is not set" do
      file = file("write_file_test.nt")
      File.write!(file, "")

      assert {:error, %File.Error{reason: :eexist}} =
               Serialization.write_file(@example_graph, file, format: :ntriples, stream: true)

      assert File.read!(file) == ""
      File.rm(file)
    end
  end

  describe "write_file!/2" do
    test "without :format option, i.e. via file extension and without streaming" do
      file = file("write_file_test.ttl")
      if File.exists?(file), do: File.rm(file)

      assert Serialization.write_file!(@example_graph, file, prefixes: %{"" => EX.__base_iri__()}) ==
               :ok

      assert File.exists?(file)
      assert File.read!(file) == @example_turtle_string
      File.rm(file)
    end

    test "with format name and with streaming" do
      file = file("write_file_test.nt")
      if File.exists?(file), do: File.rm(file)

      assert Serialization.write_file!(@example_graph, file, format: :ntriples) == :ok
      assert File.exists?(file)
      assert File.read!(file) == @example_ntriples_string
      File.rm(file)
    end
  end

  test ":gzip opt" do
    # first ensure that :gzip is not ignored on both read and write which would lead to a false positive
    file = file("gzip_test.gz")
    Serialization.write_file!(@example_graph, file, format: :turtle, gzip: true, force: true)
    assert_raise EncodingError, fn -> Serialization.read_file!(file, format: :turtle) end

    Serialization.write_file!(@example_graph, file,
      format: :ntriples,
      gzip: true,
      stream: true,
      force: true
    )

    expected_error =
      if Version.match?(System.version(), ">= 1.17.0") do
        EncodingError
      else
        UndefinedFunctionError
      end

    assert_raise expected_error, fn ->
      Serialization.read_file!(file, format: :ntriples, stream: true)
    end

    :ok = Serialization.write_file(@example_graph, file, format: :turtle, gzip: true, force: true)
    assert {:error, _} = Serialization.read_file(file, format: :turtle)

    :ok =
      Serialization.write_file(@example_graph, file,
        format: :ntriples,
        gzip: true,
        stream: true,
        force: true
      )

    assert {:error, _} = Serialization.read_file(file, format: :ntriples, stream: true)

    # start of the actual tests
    assert :ok =
             Serialization.write_file(@example_graph, file,
               format: :turtle,
               gzip: true,
               force: true
             )

    assert Serialization.read_file(file, format: :turtle, gzip: true) == {:ok, @example_graph}

    assert :ok =
             Serialization.write_file(@example_graph, file,
               format: :ntriples,
               gzip: true,
               stream: true,
               force: true
             )

    assert Serialization.read_file(file, format: :ntriples, stream: true, gzip: true) ==
             {:ok, Graph.clear_metadata(@example_graph)}

    assert :ok =
             Serialization.write_file!(@example_graph, file,
               format: :turtle,
               gzip: true,
               force: true
             )

    assert Serialization.read_file!(file, format: :turtle, gzip: true) == @example_graph

    assert :ok =
             Serialization.write_file!(@example_graph, file,
               format: :ntriples,
               gzip: true,
               stream: true,
               force: true
             )

    assert Serialization.read_file!(file, format: :ntriples, stream: true, gzip: true) ==
             Graph.clear_metadata(@example_graph)
  end

  describe "format detection" do
    test "without a format" do
      assert Serialization.read_string(@example_turtle_string, []) ==
               {:error, %UnknownFormatError{}}

      assert_raise UnknownFormatError,
                   "unable to detect serialization format: no format specified",
                   fn -> Serialization.write_string!(@example_graph, []) end
    end

    test "with an unknown media type" do
      assert Serialization.read_string(@example_turtle_string, media_type: "text/foo") ==
               {:error, %UnknownFormatError{media_type: "text/foo"}}
    end

    test "with an unknown file extension" do
      assert Serialization.read_file("foo.bar") ==
               {:error, %UnknownFormatError{file: "foo.bar"}}

      assert Serialization.read_file("foo") == {:error, %UnknownFormatError{file: "foo"}}

      assert_raise UnknownFormatError,
                   ~s[unable to detect serialization format: no available format for file name "foo.bar"],
                   fn -> Serialization.read_file!("foo.bar") end
    end

    test "a format which is given has to resolve, whatever the other criteria say" do
      assert Serialization.read_file(@example_turtle_file, format: :tutrle) ==
               {:error, %UnknownFormatError{name: :tutrle}}

      assert Serialization.read_file(@example_turtle_file,
               format: :tutrle,
               media_type: "text/turtle"
             ) == {:error, %UnknownFormatError{name: :tutrle}}

      assert Serialization.write_file(@example_graph, "foo.bar", format: :foo) ==
               {:error, %UnknownFormatError{name: :foo}}

      path = file("explicit_format_test.ttl")
      on_exit(fn -> File.rm(path) end)

      assert Serialization.write_file(@example_graph, path, format: :nquad, force: true) ==
               {:error, %UnknownFormatError{name: :nquad}}

      refute File.exists?(path)

      assert_raise UnknownFormatError,
                   "unable to detect serialization format: no available format for name :tutrle",
                   fn -> Serialization.read_file!(@example_turtle_file, format: :tutrle) end
    end

    test "a media type which is given has to resolve, whatever the file name says" do
      assert Serialization.read_file(@example_turtle_file, media_type: "text/tutrle") ==
               {:error, %UnknownFormatError{media_type: "text/tutrle"}}
    end

    test "the format wins over the media type and the media type over the file name" do
      assert Serialization.read_file(@example_ntriples_file,
               format: :ntriples,
               media_type: "text/turtle"
             ) == {:ok, Graph.clear_metadata(@example_graph)}

      # a criterion of a lower rank is not looked at
      assert Serialization.read_file(@example_ntriples_file,
               format: :ntriples,
               media_type: "text/foo"
             ) == {:ok, Graph.clear_metadata(@example_graph)}

      assert {:error, %ParseError{format: NTriples, line: 1}} =
               Serialization.read_file(@example_turtle_file, media_type: "application/n-triples")
    end

    test "nil counts as not given" do
      assert Serialization.read_file(@example_turtle_file, format: nil, media_type: nil) ==
               {:ok, @example_graph}

      assert Serialization.read_string(@example_turtle_string,
               format: nil,
               media_type: "text/turtle"
             ) == {:ok, @example_graph}
    end

    test "with name aliases, media types with parameters and extensions in uppercase" do
      assert Serialization.read_string(@example_turtle_string, format: "TTL") ==
               {:ok, @example_graph}

      assert Serialization.read_string(@example_ntriples_string, format: "N-Triples") ==
               {:ok, Graph.clear_metadata(@example_graph)}

      assert Serialization.read_string(@example_turtle_string,
               media_type: "text/turtle; charset=utf-8"
             ) == {:ok, @example_graph}

      path = file("uppercase_extension_test.TTL")
      on_exit(fn -> File.rm(path) end)

      assert Serialization.write_file(@example_graph, path, force: true) == :ok
      assert Serialization.read_file(path) == {:ok, @example_graph}
    end

    test "with a format of the :additional_formats configuration" do
      assert Serialization.read_string("content", format: :test_registered) ==
               {:ok, Dataset.new()}

      assert_received {:decode, "content", []}

      assert Serialization.write_string(@example_graph,
               media_type: "application/x-test-registered"
             ) == {:ok, "encoded"}

      assert_received {:encode, %Dataset{}, _opts}

      path = file("additional_format_test.registered")
      on_exit(fn -> File.rm(path) end)

      assert Serialization.write_file(@example_graph, path, force: true) == :ok
      assert File.read!(path) == "encoded"
      assert Serialization.read_file(path) == {:ok, Dataset.new()}
      assert_received {:decode, "encoded", []}
    end
  end

  describe "formats/1" do
    test "returns the available formats in the order of their declaration" do
      assert Serialization.formats() == [
               RDF.Turtle,
               RDF.TriG,
               RDF.NTriples,
               RDF.NQuads,
               RegisteredFormat,
               CollidingFormat
             ]

      assert Serialization.available_formats() == Serialization.formats()
    end

    test "with filters" do
      assert Serialization.formats(structure_type: :dataset) ==
               [RDF.TriG, RDF.NQuads, RegisteredFormat]

      assert Serialization.formats(read: false) == [CollidingFormat]
      assert Serialization.formats(write: true) == Serialization.formats()
      assert Serialization.formats(write: false) == []
      assert Serialization.formats(read_stream: true) == [RDF.NTriples, RDF.NQuads]

      assert Serialization.formats(write_stream: true) ==
               [RDF.NTriples, RDF.NQuads, RegisteredFormat, CollidingFormat]

      assert Serialization.formats(rdf_star: false) == [RegisteredFormat, CollidingFormat]

      assert Serialization.formats(structure_type: :graph, read: true, write_stream: true) ==
               [RDF.NTriples]

      assert Serialization.available_formats(structure_type: :dataset, read_stream: true) ==
               [RDF.NQuads]
    end

    test "invalid filters raise" do
      assert_raise NimbleOptions.ValidationError, ~r/unknown options \[:streaming\]/, fn ->
        Serialization.formats(streaming: true)
      end

      assert_raise NimbleOptions.ValidationError, ~r/invalid value for :read option/, fn ->
        Serialization.formats(read: :yes)
      end

      assert_raise NimbleOptions.ValidationError, ~r/^duplicate options \[:read\]: /, fn ->
        Serialization.formats(read: true, read: false)
      end
    end
  end

  test "declared_formats/0" do
    assert Serialization.declared_formats() == [
             RDF.Turtle,
             RDF.TriG,
             RDF.NTriples,
             RDF.NQuads,
             JSON.LD,
             RDF.XML,
             RegisteredFormat,
             CollidingFormat
           ]
  end

  test "media_types/0" do
    assert Serialization.media_types() == [
             "text/turtle",
             "application/x-turtle",
             "application/trig",
             "application/x-trig",
             "application/n-triples",
             "application/n-quads",
             "text/x-nquads",
             "application/x-test-registered",
             "application/x-test-colliding"
           ]
  end

  test "extensions/0" do
    assert Serialization.extensions() == [
             "ttl",
             "trig",
             "nt",
             "nq",
             "registered",
             "colliding",
             "shared"
           ]
  end

  describe "format/1" do
    test "with the name of a format" do
      for {name, format} <- [
            turtle: RDF.Turtle,
            trig: RDF.TriG,
            ntriples: RDF.NTriples,
            nquads: RDF.NQuads,
            test_registered: RegisteredFormat,
            test_colliding: CollidingFormat
          ] do
        assert Serialization.format(name) == format
        assert Serialization.format(to_string(name)) == format
      end
    end

    test "with a name alias" do
      for {name, format} <- [
            {"ttl", RDF.Turtle},
            {"n-triples", RDF.NTriples},
            {"nt", RDF.NTriples},
            {"n-quads", RDF.NQuads},
            {"nq", RDF.NQuads}
          ] do
        assert Serialization.format(name) == format
        assert Serialization.format(String.to_atom(name)) == format
      end
    end

    test "without regard to case" do
      assert Serialization.format("Turtle") == RDF.Turtle
      assert Serialization.format("TURTLE") == RDF.Turtle
      assert Serialization.format("TriG") == RDF.TriG
      assert Serialization.format("N-Triples") == RDF.NTriples
      assert Serialization.format("N-Quads") == RDF.NQuads
      assert Serialization.format(:Turtle) == RDF.Turtle
      assert Serialization.format(:TTL) == RDF.Turtle
      assert Serialization.format(:NQuads) == RDF.NQuads
    end

    test "the name of a format wins over a name alias of another format, wherever it is declared" do
      # of a format declared before it
      assert "test_colliding" in RegisteredFormat.name_aliases()
      assert Serialization.format("test_colliding") == CollidingFormat
      assert Serialization.format(:test_colliding) == CollidingFormat
      # of a format declared after it
      assert "turtle" in CollidingFormat.name_aliases()
      assert Serialization.format("turtle") == RDF.Turtle
      assert Serialization.format("test_registered") == RegisteredFormat
    end

    test "of the formats with the same name alias the one declared first wins" do
      assert "ttl" in CollidingFormat.name_aliases()
      assert Serialization.format("ttl") == RDF.Turtle
      assert Serialization.format("registered") == RegisteredFormat
    end

    test "with an unknown name" do
      assert Serialization.format("foo") == nil
      assert Serialization.format(:foo) == nil
      assert Serialization.format("") == nil
      assert Serialization.format(nil) == nil
      assert Serialization.format(42) == nil
      # a declared format which is not available
      assert Serialization.format(:jsonld) == nil
      assert Serialization.format("rdf_xml") == nil
    end

    test "creates no atom from a string" do
      name = "unknown_format_#{System.unique_integer([:positive])}"

      assert Serialization.format(name) == nil
      assert_raise ArgumentError, fn -> String.to_existing_atom(name) end
    end

    # The suite can't show this in its own VM: the atoms of the format names exist as soon
    # as a test file mentions them, and other tests load the format modules. A peer node has
    # a fresh atom table. The names must be given as strings, since an atom in the call
    # would create it on the peer.
    test "with a string on a node which has not loaded the format modules" do
      {:ok, peer, _node} =
        :peer.start_link(%{connection: :standard_io, args: [~c"-pa" | :code.get_path()]})

      try do
        # the first use of the registry on the node is the one of a generic function
        assert :peer.call(peer, RDF.Serialization, :read_string, [
                 @example_turtle_string,
                 [format: "turtle"]
               ]) == {:ok, @example_graph}

        for {name, format} <- [
              {"nquads", RDF.NQuads},
              {"turtle", RDF.Turtle},
              {"n-triples", RDF.NTriples},
              {"TriG", RDF.TriG}
            ] do
          assert :peer.call(peer, RDF.Serialization, :format, [name]) == format
        end
      after
        :peer.stop(peer)
      end
    end
  end

  test "format!/1" do
    assert Serialization.format!(:turtle) == RDF.Turtle
    assert Serialization.format!("nt") == RDF.NTriples

    assert_raise UnknownFormatError,
                 ~s[unable to detect serialization format: no available format for name "foo"],
                 fn -> Serialization.format!("foo") end
  end

  describe "format_by_media_type/1" do
    test "with the canonical media type of a format" do
      for format <- Serialization.formats() do
        assert Serialization.format_by_media_type(format.media_type()) == format
      end
    end

    test "with a further media type of a format" do
      assert Serialization.format_by_media_type("application/x-turtle") == RDF.Turtle
      assert Serialization.format_by_media_type("application/x-trig") == RDF.TriG
      assert Serialization.format_by_media_type("text/x-nquads") == RDF.NQuads
    end

    test "ignores parameters, whitespace around them and case" do
      for media_type <- [
            "text/turtle; charset=utf-8",
            "text/turtle;charset=UTF-8",
            "text/turtle ; version=1.2",
            "text/turtle;",
            " text/turtle\t",
            "TEXT/Turtle",
            "Text/Turtle; Charset=\"utf-8\"; profile=\"http://example.com/a;b\""
          ] do
        assert Serialization.format_by_media_type(media_type) == RDF.Turtle
      end

      assert Serialization.format_by_media_type("Application/X-TriG; version=1.2") == RDF.TriG
    end

    test "the canonical media type of a format wins over a further one of another format, wherever it is declared" do
      # of a format declared before it
      assert "application/x-test-colliding" in RegisteredFormat.media_types()
      assert Serialization.format_by_media_type("application/x-test-colliding") == CollidingFormat
      # of a format declared after it
      assert "text/turtle" in CollidingFormat.media_types()
      assert Serialization.format_by_media_type("text/turtle") == RDF.Turtle

      assert Serialization.format_by_media_type("application/x-test-registered") ==
               RegisteredFormat
    end

    test "of the formats with the same further media type the one declared first wins" do
      assert "application/x-turtle" in CollidingFormat.media_types()
      assert Serialization.format_by_media_type("application/x-turtle") == RDF.Turtle
    end

    test "with an unknown media type" do
      assert Serialization.format_by_media_type("text/foo") == nil
      assert Serialization.format_by_media_type("text / turtle") == nil
      assert Serialization.format_by_media_type("turtle") == nil
      assert Serialization.format_by_media_type("") == nil
      assert Serialization.format_by_media_type(nil) == nil
      assert Serialization.format_by_media_type(:turtle) == nil
      # a declared format which is not available
      assert Serialization.format_by_media_type("application/ld+json") == nil
    end

    test "text/plain is no media type of N-Triples" do
      assert Serialization.format_by_media_type("text/plain") == nil
    end
  end

  test "format_by_media_type!/1" do
    assert Serialization.format_by_media_type!("text/turtle; charset=utf-8") == RDF.Turtle

    assert_raise UnknownFormatError,
                 ~s[unable to detect serialization format: no available format for media type "text/foo"],
                 fn -> Serialization.format_by_media_type!("text/foo") end
  end

  describe "format_by_extension/1" do
    test "with the first extension of a format" do
      for format <- Serialization.formats() do
        assert Serialization.format_by_extension(format.extension()) == format
        assert Serialization.format_by_extension("." <> format.extension()) == format
      end
    end

    test "without regard to case" do
      assert Serialization.format_by_extension("TTL") == RDF.Turtle
      assert Serialization.format_by_extension(".Nt") == RDF.NTriples
    end

    test "the first extension of a format wins over a further one of another format, wherever it is declared" do
      # of a format declared before it
      assert "colliding" in RegisteredFormat.extensions()
      assert Serialization.format_by_extension("colliding") == CollidingFormat
      # of a format declared after it
      assert "ttl" in CollidingFormat.extensions()
      assert Serialization.format_by_extension("ttl") == RDF.Turtle
      assert Serialization.format_by_extension("registered") == RegisteredFormat
    end

    test "of the formats with the same further extension the one declared first wins" do
      assert "shared" in RegisteredFormat.extensions()
      assert "shared" in CollidingFormat.extensions()
      assert Serialization.format_by_extension("shared") == RegisteredFormat
    end

    test "with an unknown extension" do
      assert Serialization.format_by_extension("foo") == nil
      assert Serialization.format_by_extension("") == nil
      assert Serialization.format_by_extension(".") == nil
      assert Serialization.format_by_extension(nil) == nil
      assert Serialization.format_by_extension(:ttl) == nil
      # a declared format which is not available
      assert Serialization.format_by_extension("jsonld") == nil
    end
  end

  test "format_by_extension!/1" do
    assert Serialization.format_by_extension!(".ttl") == RDF.Turtle

    assert_raise UnknownFormatError,
                 ~s[unable to detect serialization format: no available format for extension ".foo"],
                 fn -> Serialization.format_by_extension!(".foo") end
  end

  describe "format_by_iri/1" do
    test "with the IRI of a format" do
      assert Serialization.format_by_iri("http://www.w3.org/ns/formats/TriG") == RDF.TriG

      assert Serialization.format_by_iri(~I<http://www.w3.org/ns/formats/N-Triples>) ==
               RDF.NTriples

      assert Serialization.format_by_iri(URI.parse("http://www.w3.org/ns/formats/N-Quads")) ==
               RDF.NQuads

      assert Serialization.format_by_iri("http://example.com/formats/registered") ==
               RegisteredFormat
    end

    test "among formats with the same IRI the one declared first wins" do
      assert CollidingFormat.iri() == RDF.Turtle.iri()
      assert Serialization.format_by_iri("http://www.w3.org/ns/formats/Turtle") == RDF.Turtle
    end

    test "with an unknown IRI" do
      assert Serialization.format_by_iri("http://example.com/formats/foo") == nil
      assert Serialization.format_by_iri(nil) == nil
      # the IRIs are compared as they are
      assert Serialization.format_by_iri("https://www.w3.org/ns/formats/Turtle") == nil
      # a declared format which is not available
      assert Serialization.format_by_iri("http://www.w3.org/ns/formats/JSON-LD") == nil
    end
  end

  test "format_by_iri!/1" do
    assert Serialization.format_by_iri!("http://www.w3.org/ns/formats/Turtle") == RDF.Turtle

    assert_raise UnknownFormatError,
                 ~s[unable to detect serialization format: no available format for IRI "http://example.com/foo"],
                 fn -> Serialization.format_by_iri!("http://example.com/foo") end
  end

  describe "options" do
    test "the options for the format detection are not passed to the format" do
      assert Serialization.read_string(@example_ntriples_string,
               format: :ntriples,
               media_type: "application/n-triples"
             ) == {:ok, Graph.clear_metadata(@example_graph)}
    end

    test "an option for the format detection raises, when it is given more than once" do
      assert_raise NimbleOptions.ValidationError, ~r/^duplicate options \[:format\]: /, fn ->
        Serialization.read_string(@example_ntriples_string, format: :ntriples, format: :turtle)
      end

      assert_raise NimbleOptions.ValidationError, ~r/^duplicate options \[:media_type\]: /, fn ->
        Serialization.write_string!(@example_graph,
          media_type: "text/turtle",
          indent: 2,
          media_type: "text/turtle"
        )
      end

      assert_raise NimbleOptions.ValidationError, ~r/^duplicate options \[:format\]: /, fn ->
        Serialization.read_file(@example_turtle_file, format: :turtle, format: :turtle)
      end

      # also when no format can be detected
      assert_raise NimbleOptions.ValidationError, ~r/^duplicate options \[:format\]: /, fn ->
        Serialization.read_string(@example_ntriples_string, format: :unknown, format: :ntriples)
      end
    end

    test "options the format doesn't know are ignored" do
      assert Serialization.read_string(@example_ntriples_string,
               format: :ntriples,
               base_iri: "http://example.com/"
             ) == {:ok, Graph.clear_metadata(@example_graph)}

      assert Serialization.write_string(@example_graph, format: :ntriples, prefix: [ex: EX]) ==
               {:ok, @example_ntriples_string}

      assert_raise NimbleOptions.ValidationError, ~r/unknown options \[:prefix\]/, fn ->
        NTriples.write_string(@example_graph, prefix: [ex: EX])
      end
    end

    test "all options are kept for a codec which declares its options for any key" do
      opts = [vendor: 3, indent: 2]

      assert Serialization.Options.applicable(opts, :write_string, AnyOptionsEncoder) == opts

      assert Serialization.Options.applicable(opts, :write_string, RDF.Turtle.Encoder) ==
               [indent: 2]
    end

    test "an option the format knows raises, when it is given more than once" do
      assert_raise NimbleOptions.ValidationError, ~r/^duplicate options \[:indent\]: /, fn ->
        Serialization.write_string(@example_graph, format: :turtle, indent: 2, indent: 4)
      end

      assert Serialization.write_string(@example_graph, format: :ntriples, indent: 2, indent: 4) ==
               {:ok, @example_ntriples_string}
    end

    test "invalid values of the options the format knows raise" do
      assert_raise NimbleOptions.ValidationError, ~r/invalid value for :indent option/, fn ->
        Serialization.write_string(@example_graph, format: :turtle, indent: "two")
      end

      assert_raise NimbleOptions.ValidationError, ~r/invalid value for :gzip option/, fn ->
        Serialization.read_file(@example_turtle_file, gzip: "yes")
      end

      assert Serialization.write_string(@example_graph, format: :ntriples, indent: "two") ==
               {:ok, @example_ntriples_string}
    end
  end
end
