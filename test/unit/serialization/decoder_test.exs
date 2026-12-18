defmodule RDF.Serialization.DecoderTest do
  use RDF.Test.Case

  doctest RDF.Serialization.Decoder

  alias RDF.Serialization.ParseError
  alias RDF.{NQuads, NTriples, TriG, Turtle}

  defmodule FailingDecoder do
    use RDF.Serialization.Decoder, streaming: :supported, options: [foo: [type: :integer]]

    @impl true
    def decode(_content, _opts \\ []), do: {:error, %ParseError{description: "failed"}}

    @impl true
    def decode_from_stream(_stream, _opts \\ []), do: {:error, %ParseError{description: "failed"}}
  end

  defp compile_decoder(opts, body \\ "") do
    Code.eval_string("""
    defmodule RDF.Serialization.DecoderTest.Decoder#{System.unique_integer([:positive])} do
      use RDF.Serialization.Decoder#{opts}

      @impl true
      def decode(_content, _opts \\\\ []), do: {:ok, RDF.Graph.new()}

      #{body}
    end
    """)
  end

  describe "streaming declaration" do
    test "of the built-in decoders" do
      for decoder <- [NTriples.Decoder, NQuads.Decoder] do
        assert decoder.streaming() == :preferred
        assert decoder.stream_support?() == true
      end

      for decoder <- [Turtle.Decoder, TriG.Decoder] do
        assert decoder.streaming() == false
        assert decoder.stream_support?() == false
      end
    end

    test "with a stream function" do
      assert FailingDecoder.streaming() == :supported
      assert FailingDecoder.stream_support?() == true
    end

    test "without the stream function is a compile error" do
      assert_raise CompileError,
                   ~r/declares `streaming: :supported`, but does not implement decode_from_stream\/2/,
                   fn -> compile_decoder(", streaming: :supported") end

      assert_raise CompileError,
                   ~r/declares `streaming: :preferred`, but does not implement decode_from_stream\/2/,
                   fn -> compile_decoder(", streaming: :preferred") end

      assert_raise CompileError,
                   ~r/declares `streaming: :supported`, but does not implement decode_from_stream\/2/,
                   fn ->
                     compile_decoder(
                       ", streaming: :supported",
                       "defp decode_from_stream(_stream, _opts), do: {:ok, RDF.Graph.new()}"
                     )
                   end
    end

    test "a stream function without the declaration is a compile error" do
      assert_raise CompileError,
                   ~r/implements decode_from_stream\/2, but does not declare it/,
                   fn ->
                     compile_decoder(
                       "",
                       "def decode_from_stream(_stream, _opts), do: {:ok, RDF.Graph.new()}"
                     )
                   end
    end

    test "invalid values" do
      assert_raise ArgumentError, ~r/invalid value for :streaming option/, fn ->
        compile_decoder(", streaming: true")
      end

      assert_raise ArgumentError, ~r/unknown options \[:stream\]/, fn ->
        compile_decoder(", stream: :supported")
      end
    end
  end

  describe "options/0" do
    test "of the built-in decoders" do
      assert NTriples.Decoder.options() == []
      assert NQuads.Decoder.options() == []
      assert Keyword.keys(Turtle.Decoder.options()) == [:base_iri, :base, :bnode_gen]
      assert Keyword.keys(TriG.Decoder.options()) == [:base_iri, :base, :bnode_gen]
    end

    test "of a decoder with declared options" do
      assert FailingDecoder.options() == [foo: [type: :integer]]
    end

    test "of a decoder without declared options" do
      assert RDF.Test.ReportingDecoder.options() == nil
    end

    test "a default or a required option in the schema is a compile error" do
      assert_raise ArgumentError,
                   ~r/the schema of the :options declares a :default or :required for \[:foo\], which is not supported/,
                   fn ->
                     compile_decoder(
                       ", options: [foo: [type: :integer, default: 1], bar: [type: :atom]]"
                     )
                   end

      assert_raise ArgumentError, ~r/a :default or :required for \[:foo, :baz\]/, fn ->
        compile_decoder(
          ", options: [foo: [required: true], bar: [required: false], baz: [default: nil]]"
        )
      end
    end
  end

  describe "generated bang functions" do
    test "raise the returned error" do
      assert_raise ParseError, "parse error: failed", fn -> FailingDecoder.decode!("") end

      assert_raise ParseError, "parse error: failed", fn ->
        FailingDecoder.decode_from_stream!([""])
      end
    end

    test "return the decoded data" do
      assert Turtle.Decoder.decode!("") == Graph.new()
      assert NTriples.Decoder.decode_from_stream!([""]) == Graph.new()
    end
  end
end
