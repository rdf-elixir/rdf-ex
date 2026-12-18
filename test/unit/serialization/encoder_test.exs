defmodule RDF.Serialization.EncoderTest do
  use RDF.Test.Case

  doctest RDF.Serialization.Encoder

  alias RDF.Test.{ReportingEncoder, StatementsEncoder, StreamingEncoder}
  alias RDF.{NQuads, NTriples, TriG, Turtle}

  defmodule Error do
    defexception message: "failed"
  end

  defmodule FailingEncoder do
    use RDF.Serialization.Encoder

    @impl true
    def encode(_data, _opts \\ []), do: {:error, %Error{}}
  end

  defp compile_encoder(opts, body \\ "") do
    Code.eval_string("""
    defmodule RDF.Serialization.EncoderTest.Encoder#{System.unique_integer([:positive])} do
      use RDF.Serialization.Encoder#{opts}

      @impl true
      def encode(_data, _opts \\\\ []), do: {:ok, ""}

      #{body}
    end
    """)
  end

  describe "streaming declaration" do
    test "of the built-in encoders" do
      for encoder <- [NTriples.Encoder, NQuads.Encoder] do
        assert encoder.streaming() == :preferred
        assert encoder.stream_support?() == true
        assert encoder.non_streaming_options() == [:sort]
      end

      for encoder <- [Turtle.Encoder, TriG.Encoder] do
        assert encoder.streaming() == false
        assert encoder.stream_support?() == false
        assert encoder.non_streaming_options() == []
      end
    end

    test "with a stream function" do
      assert ReportingEncoder.streaming() == :supported
      assert ReportingEncoder.stream_support?() == true
      assert ReportingEncoder.non_streaming_options() == []

      assert StreamingEncoder.streaming() == :preferred
      assert StreamingEncoder.stream_support?() == true
      assert StreamingEncoder.non_streaming_options() == [:whole]
    end

    test "without the stream function is a compile error" do
      assert_raise CompileError,
                   ~r/declares `streaming: :supported`, but does not implement stream\/2/,
                   fn -> compile_encoder(", streaming: :supported") end

      assert_raise CompileError,
                   ~r/declares `streaming: :preferred`, but does not implement stream\/2/,
                   fn -> compile_encoder(", streaming: :preferred") end

      assert_raise CompileError,
                   ~r/declares `streaming: :supported`, but does not implement stream\/2/,
                   fn ->
                     compile_encoder(
                       ", streaming: :supported",
                       "defp stream(_data, _opts), do: []"
                     )
                   end
    end

    test "a stream function without the declaration is a compile error" do
      assert_raise CompileError, ~r/implements stream\/2, but does not declare it/, fn ->
        compile_encoder("", "def stream(_data, _opts), do: []")
      end
    end

    test "invalid values" do
      assert_raise ArgumentError, ~r/invalid value for :streaming option/, fn ->
        compile_encoder(", streaming: true")
      end

      assert_raise ArgumentError, ~r/invalid list in :non_streaming_options option/, fn ->
        compile_encoder(~s|, non_streaming_options: ["sort"]|)
      end
    end
  end

  describe "input declaration" do
    test "of the built-in encoders" do
      assert NTriples.Encoder.input() == :statements
      assert NQuads.Encoder.input() == :statements
      assert Turtle.Encoder.input() == :structure
      assert TriG.Encoder.input() == :structure
    end

    test "is the structure of the format by default" do
      assert ReportingEncoder.input() == :structure
      assert StatementsEncoder.input() == :statements
    end

    test "invalid values" do
      assert_raise ArgumentError, ~r/invalid value for :input option/, fn ->
        compile_encoder(", input: :graph")
      end
    end

    test "the line-based encoders encode any enumerable of statements" do
      triple = RDF.triple(EX.S, EX.p(), EX.O)
      line = "<http://example.com/S> <http://example.com/p> <http://example.com/O> .\n"

      for encoder <- [NTriples.Encoder, NQuads.Encoder] do
        assert encoder.encode([triple, triple]) == {:ok, line <> line}
        assert encoder.encode(Stream.map([triple], & &1)) == {:ok, line}
        assert [triple] |> Stream.cycle() |> encoder.stream() |> Enum.take(2) == [line, line]
      end
    end
  end

  describe "options/0" do
    test "of the built-in encoders" do
      assert Keyword.keys(NTriples.Encoder.options()) == [:sort]
      assert Keyword.keys(NQuads.Encoder.options()) == [:sort]

      shared = [
        :base_iri,
        :directive_style,
        :implicit_base,
        :base_description,
        :line_prefix,
        :single_triple_lines,
        :typed_standalone_lists,
        :indent,
        :indent_width,
        :pn_local_validation,
        :rdf_star
      ]

      assert Keyword.keys(Turtle.Encoder.options()) == [:content, :prefixes, :base] ++ shared

      assert Keyword.keys(TriG.Encoder.options()) ==
               [:content, :prefixes, :base, :sort_graphs] ++ shared
    end

    test "of an encoder without declared options" do
      assert ReportingEncoder.options() == nil
    end

    test "a default or a required option in the schema is a compile error" do
      assert_raise ArgumentError,
                   ~r/the schema of the :options declares a :default or :required for \[:foo\], which is not supported/,
                   fn ->
                     compile_encoder(
                       ", options: [foo: [type: :integer, default: 1], bar: [type: :atom]]"
                     )
                   end

      assert_raise ArgumentError, ~r/a :default or :required for \[:foo, :baz\]/, fn ->
        compile_encoder(
          ", options: [foo: [required: true], bar: [required: false], baz: [default: nil]]"
        )
      end
    end
  end

  describe "generated bang function" do
    test "raises the returned error" do
      assert_raise Error, "failed", fn -> FailingEncoder.encode!(Graph.new()) end
    end

    test "returns the encoded data" do
      assert NTriples.Encoder.encode!(Graph.new()) == ""
    end
  end
end
