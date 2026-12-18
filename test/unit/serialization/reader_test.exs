defmodule RDF.Serialization.ReaderTest do
  use RDF.Test.Case

  doctest RDF.Serialization.Reader

  alias RDF.Serialization.{InvalidEncodingError, ParseError, UnsupportedCapabilityError}
  alias RDF.Test.DatasetFormat
  alias RDF.{NTriples, Turtle}

  @moduletag :tmp_dir

  @graph Graph.new({EX.S, EX.p(), EX.O})
  @ntriples "<http://example.com/S> <http://example.com/p> <http://example.com/O> .\n"
  @invalid_ntriples @ntriples <> "<http://example.com/S> <http://example.com/p> .\n"
  @latin1 "<http://example.com/S> <http://example.com/p> \"caf" <> <<0xE9>> <> "\" .\n"

  defp file(%{tmp_dir: tmp_dir}, name, content) do
    path = Path.join(tmp_dir, name)
    File.write!(path, content)
    path
  end

  describe "options" do
    test "an option the decoder doesn't declare raises" do
      assert_raise NimbleOptions.ValidationError, ~r/unknown options \[:bas\]/, fn ->
        Turtle.read_string("", bas: "http://example.org/")
      end

      assert_raise NimbleOptions.ValidationError, ~r/unknown options \[:base\]/, fn ->
        NTriples.read_string!("", base: "http://example.org/")
      end

      assert_raise NimbleOptions.ValidationError, ~r/unknown options \[:base\]/, fn ->
        NTriples.read_stream([""], base: "http://example.org/")
      end
    end

    test "an invalid value raises", context do
      assert_raise NimbleOptions.ValidationError, ~r/invalid value for :base_iri option/, fn ->
        Turtle.read_string("", base_iri: 42)
      end

      assert_raise NimbleOptions.ValidationError, ~r/invalid value for :stream option/, fn ->
        NTriples.read_file(file(context, "data.nt", @ntriples), stream: :yes)
      end
    end

    test "the error for an unknown option names the options of the reader and of the decoder",
         context do
      error =
        assert_raise NimbleOptions.ValidationError, fn ->
          NTriples.read_file!(file(context, "data.nt", @ntriples), sort: true)
        end

      assert Exception.message(error) ==
               "unknown options [:sort], valid options are: [:stream, :gzip, :file_mode]"

      error =
        assert_raise NimbleOptions.ValidationError, fn ->
          Turtle.read_file(file(context, "data.ttl", @ntriples), bas: "http://example.org/")
        end

      assert Exception.message(error) ==
               "unknown options [:bas], valid options are: " <>
                 "[:stream, :gzip, :file_mode, :base_iri, :base, :bnode_gen]"
    end

    test "an option which is given more than once raises", context do
      assert_raise NimbleOptions.ValidationError, ~r/^duplicate options \[:base_iri\]: /, fn ->
        Turtle.read_string("", base_iri: "http://example.org/", base_iri: "http://example.com/")
      end

      assert_raise NimbleOptions.ValidationError, ~r/^duplicate options \[:gzip\]: /, fn ->
        NTriples.read_file(file(context, "data.nt", @ntriples), gzip: false, gzip: false)
      end
    end

    test "all options are passed to a decoder which doesn't declare its options" do
      assert DatasetFormat.read_string("content", foo: 1) == {:ok, Dataset.new()}
      assert_received {:decode, "content", [foo: 1]}
    end

    test "the options of the reader are not passed to the decoder", context do
      file = file(context, "data.test", "content")

      assert DatasetFormat.read_file(file, gzip: false, foo: 1, file_mode: [:read]) ==
               {:ok, Dataset.new()}

      assert_received {:decode, "content", [foo: 1]}
    end
  end

  describe "read_stream/2" do
    test "errors of the file of the given stream are returned", context do
      missing = Path.join(context.tmp_dir, "missing.nt")

      assert missing |> File.stream!() |> NTriples.read_stream() ==
               {:error, %File.Error{reason: :enoent, action: "stream", path: missing}}

      assert_raise File.Error, fn -> missing |> File.stream!() |> NTriples.read_stream!() end
    end

    test "input which is not UTF-8", context do
      stream = context |> file("latin1.nt", @latin1) |> File.stream!([:utf8])

      assert NTriples.read_stream(stream) == {:error, %InvalidEncodingError{format: NTriples}}

      assert_raise InvalidEncodingError, "the N-Triples input is not valid UTF-8", fn ->
        NTriples.read_stream!(stream)
      end
    end
  end

  describe "read_file/2" do
    test "a format which prefers streaming is read through a stream by default", context do
      assert NTriples.read_file(file(context, "data.nt", @ntriples)) == {:ok, @graph}

      # the two ways of reading a file differ in the action of their errors
      missing = Path.join(context.tmp_dir, "missing.nt")

      assert NTriples.read_file(missing) ==
               {:error, %File.Error{reason: :enoent, action: "stream", path: missing}}

      assert NTriples.read_file(missing, stream: true) ==
               {:error, %File.Error{reason: :enoent, action: "stream", path: missing}}

      assert NTriples.read_file(missing, stream: false) ==
               {:error, %File.Error{reason: :enoent, action: "read file", path: missing}}
    end

    test "a format without streaming is not read through a stream", context do
      assert Turtle.read_file(file(context, "data.ttl", @ntriples)) ==
               {:ok, Graph.set_base_iri(@graph, RDF.default_base_iri())}

      missing = Path.join(context.tmp_dir, "missing.ttl")

      assert Turtle.read_file(missing) ==
               {:error, %File.Error{reason: :enoent, action: "read file", path: missing}}

      assert Turtle.read_file(missing, stream: true) ==
               {:error, %UnsupportedCapabilityError{format: Turtle, capability: :read_stream}}
    end

    test "parse errors", context do
      file = file(context, "invalid.nt", @invalid_ntriples)

      assert {:error, %ParseError{format: NTriples, line: 2}} = NTriples.read_file(file)

      assert {:error, %ParseError{format: NTriples, line: 2}} =
               NTriples.read_file(file, stream: false)

      assert {:error, %ParseError{format: Turtle, line: 2}} =
               Turtle.read_file(file(context, "invalid.ttl", @invalid_ntriples))
    end

    test "input which is not UTF-8", context do
      assert NTriples.read_file(file(context, "latin1.nt", @latin1)) ==
               {:error, %InvalidEncodingError{format: NTriples}}

      assert NTriples.read_file(file(context, "latin1.nt", @latin1), stream: false) ==
               {:error, %InvalidEncodingError{format: NTriples}}

      assert Turtle.read_file(file(context, "latin1.ttl", @latin1)) ==
               {:error, %InvalidEncodingError{format: Turtle}}

      assert {:ok, graph} =
               Turtle.read_file(file(context, "latin1.ttl", @latin1), file_mode: :read)

      assert Graph.include?(graph, {EX.S, EX.p(), "café"})
    end

    test "input which is not UTF-8 after valid lines", context do
      file = file(context, "latin1.nt", String.duplicate(@ntriples, 2_000) <> @latin1)

      for opts <- [[], [file_mode: [:read, :utf8]], [file_mode: [:read, encoding: :utf8]]] do
        assert NTriples.read_file(file, opts) == {:error, %InvalidEncodingError{format: NTriples}}
        assert_raise InvalidEncodingError, fn -> NTriples.read_file!(file, opts) end
      end
    end

    test "a file is read the same with and without a stream", context do
      ntriple = &~s(<http://example.com/S> <http://example.com/p#{&1}> "#{&2}" .)

      content =
        Enum.map(1..2_000, &[ntriple.(&1, String.duplicate("é☃😀", rem(&1, 20))), "\r\n"]) ++
          [
            ntriple.("long", String.duplicate("é☃😀", 20_000)),
            "\n",
            ntriple.("last", "no line end")
          ]

      file = file(context, "data.nt", content)

      assert {:ok, graph} = NTriples.read_file(file, stream: false)
      assert Graph.triple_count(graph) == 2_002
      assert NTriples.read_file(file) == {:ok, graph}
      assert NTriples.read_file(file, file_mode: [:read, encoding: :unicode]) == {:ok, graph}
    end

    test ":gzip", context do
      file = file(context, "data.nt.gz", :zlib.gzip(@ntriples))

      assert NTriples.read_file(file, gzip: true) == {:ok, @graph}
      assert NTriples.read_file(file, gzip: true, stream: false) == {:ok, @graph}
    end

    test "errors of the device are returned as File.Error", context do
      # A gzipped file with a wrong checksum fails while it is read. Without a stream the
      # process of the device crashes with a report on the log, which can't be captured.
      level = Logger.level()
      Logger.configure(level: :none)
      on_exit(fn -> Logger.configure(level: level) end)

      gzip = :zlib.gzip(@ntriples)
      size = byte_size(gzip)
      corrupt = binary_part(gzip, 0, size - 8) <> <<0::32>> <> binary_part(gzip, size - 4, 4)
      file = file(context, "corrupt.nt.gz", corrupt)
      error = %File.Error{action: "read file", path: file}

      assert NTriples.read_file(file, gzip: true) == {:error, %{error | reason: :eio}}

      assert NTriples.read_file(file, gzip: true, stream: false) ==
               {:error, %{error | reason: :terminated}}

      assert_raise File.Error, ~r/could not read file/, fn ->
        NTriples.read_file!(file, gzip: true)
      end
    end
  end

  describe "read_file!/2" do
    test "behaves like read_file/2 regarding streaming", context do
      assert NTriples.read_file!(file(context, "data.nt", @ntriples)) == @graph

      missing = Path.join(context.tmp_dir, "missing.nt")

      assert_raise File.Error, ~r/could not stream/, fn -> NTriples.read_file!(missing) end

      assert_raise File.Error, ~r/could not read file/, fn ->
        NTriples.read_file!(missing, stream: false)
      end

      assert_raise File.Error, ~r/could not read file/, fn ->
        Turtle.read_file!(Path.join(context.tmp_dir, "missing.ttl"))
      end

      assert_raise UnsupportedCapabilityError, fn ->
        Turtle.read_file!(file(context, "data.ttl", @ntriples), stream: true)
      end
    end

    test "raises the errors read_file/2 returns", context do
      file = file(context, "invalid.nt", @invalid_ntriples)

      assert_raise ParseError, ~r/^N-Triples parse error on line 2: /, fn ->
        NTriples.read_file!(file)
      end

      assert_raise ParseError, ~r/^N-Triples parse error on line 2: /, fn ->
        NTriples.read_file!(file, stream: false)
      end

      assert_raise InvalidEncodingError, "the N-Triples input is not valid UTF-8", fn ->
        NTriples.read_file!(file(context, "latin1.nt", @latin1))
      end

      assert_raise InvalidEncodingError, "the Turtle input is not valid UTF-8", fn ->
        Turtle.read_file!(file(context, "latin1.ttl", @latin1))
      end
    end
  end
end
