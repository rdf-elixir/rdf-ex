defmodule RDF.SerializationTest do
  use RDF.Test.Case

  doctest RDF.Serialization

  alias RDF.{Serialization, NTriples}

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
               {:ok, @example_graph}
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

  describe "format detection errors" do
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

      assert Serialization.write_file(@example_graph, "foo.bar", format: :foo) ==
               {:error, %UnknownFormatError{name: :foo, file: "foo.bar"}}

      assert_raise UnknownFormatError,
                   ~s[unable to detect serialization format: no available format for file name "foo.bar"],
                   fn -> Serialization.read_file!("foo.bar") end
    end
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
