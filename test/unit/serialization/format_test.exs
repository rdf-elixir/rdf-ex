defmodule RDF.Serialization.FormatTest do
  use RDF.Test.Case

  doctest RDF.Serialization.Format

  alias RDF.Serialization.UnsupportedCapabilityError
  alias RDF.Test.{DatasetFormat, GraphFormat, ReadOnlyFormat, ReportingDecoder, ReportingEncoder}
  alias RDF.{NQuads, NTriples, TriG, Turtle}

  defmodule MinimalFormat do
    use RDF.Serialization.Format, name: :minimal, structure_type: :graph
  end

  # The decoder and the encoder are defined after the format module.
  defmodule MinimalFormat.Decoder do
    use RDF.Serialization.Decoder

    @impl true
    def decode(_content, _opts \\ []), do: {:ok, RDF.Graph.new()}
  end

  defmodule MinimalFormat.Encoder do
    use RDF.Serialization.Encoder

    @impl true
    def encode(_graph, _opts \\ []), do: {:ok, "encoded"}
  end

  # Every option with a value other than its default; two media types and extensions,
  # so that the first one can be told apart from the last one.
  defmodule FullFormat do
    use RDF.Serialization.Format,
      name: :full,
      name_aliases: ["full-format", "fullformat"],
      label: "Full Format",
      iri: "http://example.com/formats/Full",
      media_types: ["application/full", "text/full"],
      extensions: ["full", "fll"],
      structure_type: :dataset,
      rdf_star_support: true,
      decoder: ReportingDecoder,
      encoder: ReportingEncoder
  end

  defmodule OverridingFormat do
    use RDF.Serialization.Format,
      name: :overriding,
      label: "Declared",
      structure_type: :graph,
      decoder: nil,
      encoder: nil

    @impl true
    def label, do: "Overridden"

    @impl true
    def read_string(content, opts \\ [default: true]), do: {:ok, {content, opts}}
  end

  describe "declared metadata" do
    test "declared values" do
      assert FullFormat.name() == :full
      assert FullFormat.name_aliases() == ["full-format", "fullformat"]
      assert FullFormat.label() == "Full Format"
      assert FullFormat.iri() == ~I<http://example.com/formats/Full>
      assert FullFormat.media_types() == ["application/full", "text/full"]
      assert FullFormat.media_type() == "application/full"
      assert FullFormat.extensions() == ["full", "fll"]
      assert FullFormat.extension() == "full"
      assert FullFormat.structure_type() == :dataset
      assert FullFormat.rdf_star_support?() == true
      assert FullFormat.decoder() == ReportingDecoder
      assert FullFormat.encoder() == ReportingEncoder
    end

    test "defaults" do
      assert MinimalFormat.name() == :minimal
      assert MinimalFormat.name_aliases() == []
      assert MinimalFormat.label() == "minimal"
      assert MinimalFormat.iri() == nil
      assert MinimalFormat.media_types() == []
      assert MinimalFormat.media_type() == nil
      assert MinimalFormat.extensions() == []
      assert MinimalFormat.extension() == nil
      assert MinimalFormat.rdf_star_support?() == false
      assert MinimalFormat.decoder() == MinimalFormat.Decoder
      assert MinimalFormat.encoder() == MinimalFormat.Encoder
    end

    test "generated functions can be overridden" do
      assert OverridingFormat.label() == "Overridden"
      assert OverridingFormat.read_string("foo") == {:ok, {"foo", [default: true]}}
      assert OverridingFormat.read_string("foo", bar: 1) == {:ok, {"foo", [bar: 1]}}
    end
  end

  describe "invalid declarations" do
    defp compile_format(opts) do
      Code.eval_string("""
      defmodule RDF.Serialization.FormatTest.Invalid#{System.unique_integer([:positive])} do
        use RDF.Serialization.Format, #{opts}
      end
      """)
    end

    test "missing required options" do
      assert_raise ArgumentError, ~r/required :name option not found/, fn ->
        compile_format("structure_type: :graph")
      end

      assert_raise ArgumentError, ~r/required :structure_type option not found/, fn ->
        compile_format("name: :foo")
      end
    end

    test "unknown options" do
      assert_raise ArgumentError, ~r/unknown options \[:media_type\]/, fn ->
        compile_format(~s[name: :foo, structure_type: :graph, media_type: "text/foo"])
      end
    end

    test "invalid values" do
      assert_raise ArgumentError, ~r/invalid value for :structure_type option/, fn ->
        compile_format("name: :foo, structure_type: :description")
      end

      assert_raise ArgumentError, ~r/invalid value for :name option/, fn ->
        compile_format(~s[name: "foo", structure_type: :graph])
      end

      assert_raise ArgumentError, ~r/invalid value for :name option/, fn ->
        compile_format("name: nil, structure_type: :graph")
      end

      assert_raise ArgumentError, ~r/invalid list in :media_types option/, fn ->
        compile_format("name: :foo, structure_type: :graph, media_types: [:foo]")
      end

      assert_raise ArgumentError, ~r/the :media_types option contains duplicates/, fn ->
        compile_format(
          ~s|name: :foo, structure_type: :graph, media_types: ["text/foo", "text/foo"]|
        )
      end

      assert_raise ArgumentError, ~r/the :extensions are given without the dot/, fn ->
        compile_format(~s|name: :foo, structure_type: :graph, extensions: [".foo"]|)
      end
    end

    test "values which are not in the form the lookups compare with" do
      assert_raise ArgumentError,
                   ~r/invalid value for :name option: expected a name in lowercase/,
                   fn ->
                     compile_format("name: :Foo, structure_type: :graph")
                   end

      for media_type <- [
            "Text/Foo",
            "text/foo; charset=utf-8",
            "text/foo ",
            "foo",
            "text/foo/bar",
            ""
          ] do
        assert_raise ArgumentError,
                     ~r/the :media_types are given as type\/subtype in lowercase and without parameters/,
                     fn ->
                       compile_format(
                         ~s|name: :foo, structure_type: :graph, media_types: [#{inspect(media_type)}]|
                       )
                     end
      end

      for {option, value} <- [
            extensions: "Foo",
            extensions: "",
            name_aliases: "Foo-Bar",
            name_aliases: " foo"
          ] do
        message =
          ~r/the :#{option} are given in lowercase, non-empty and without whitespace around them, got: /

        assert_raise ArgumentError, message, fn ->
          compile_format(~s|name: :foo, structure_type: :graph, #{option}: [#{inspect(value)}]|)
        end
      end
    end
  end

  describe "capabilities" do
    test "of the built-in formats" do
      for format <- [Turtle, TriG] do
        assert format.read_support?() == true
        assert format.write_support?() == true
        assert format.read_stream_support?() == false
        assert format.write_stream_support?() == false
        assert format.rdf_star_support?() == true
      end

      for format <- [NTriples, NQuads] do
        assert format.read_support?() == true
        assert format.write_support?() == true
        assert format.read_stream_support?() == true
        assert format.write_stream_support?() == true
        assert format.rdf_star_support?() == true
      end
    end

    test "of a format which can only be written" do
      assert GraphFormat.read_support?() == false
      assert GraphFormat.write_support?() == true
      assert GraphFormat.read_stream_support?() == false
      assert GraphFormat.write_stream_support?() == true
    end

    test "of a format which can only be read" do
      assert ReadOnlyFormat.read_support?() == true
      assert ReadOnlyFormat.write_support?() == false
      assert ReadOnlyFormat.read_stream_support?() == false
      assert ReadOnlyFormat.write_stream_support?() == false
    end

    test "a format is compiled independently of its decoder and encoder" do
      assert MinimalFormat.read_support?() == true
      assert MinimalFormat.write_support?() == true
      assert MinimalFormat.read_string("") == {:ok, RDF.Graph.new()}
      assert MinimalFormat.write_string(RDF.Graph.new()) == {:ok, "encoded"}
    end

    test "a declared decoder or encoder which doesn't exist is reported after the compilation" do
      warnings =
        ExUnit.CaptureIO.capture_io(:stderr, fn ->
          Code.compile_string("""
          defmodule RDF.Serialization.FormatTest.WithoutCodecs do
            use RDF.Serialization.Format,
              name: :without_codecs,
              structure_type: :graph,
              encoder: RDF.Serialization.FormatTest.MissingEncoder
          end

          defmodule RDF.Serialization.FormatTest.WithoutCodecs.Decoder do
            use RDF.Serialization.Decoder

            @impl true
            def decode(_content, _opts \\\\ []), do: {:ok, RDF.Graph.new()}
          end
          """)
        end)

      format = Module.concat(__MODULE__, "WithoutCodecs")

      assert warnings =~
               "the encoder RDF.Serialization.FormatTest.MissingEncoder of the serialization " <>
                 "format RDF.Serialization.FormatTest.WithoutCodecs is not available; " <>
                 "a format which can't be written is declared with `encoder: nil`"

      refute warnings =~ "the decoder"

      assert format.read_string("") == {:ok, RDF.Graph.new()}
      assert format.write_support?() == true
      assert_raise UndefinedFunctionError, fn -> format.write_string(RDF.Graph.new()) end
    end
  end

  describe "read functions of a format which can not be read" do
    @error %UnsupportedCapabilityError{format: GraphFormat, capability: :read}

    test "non-bang functions return an error" do
      assert GraphFormat.read_string("") == {:error, @error}
      assert GraphFormat.read_stream([""]) == {:error, @error}
      assert GraphFormat.read_file("foo.ttl") == {:error, @error}
    end

    test "bang functions raise the error" do
      message = "Test Graph Format does not support reading"

      assert_raise UnsupportedCapabilityError, message, fn -> GraphFormat.read_string!("") end
      assert_raise UnsupportedCapabilityError, message, fn -> GraphFormat.read_stream!([""]) end
      assert_raise UnsupportedCapabilityError, message, fn -> GraphFormat.read_file!("foo") end
    end
  end

  describe "write functions of a format which can not be written" do
    @error %UnsupportedCapabilityError{format: ReadOnlyFormat, capability: :write}

    test "non-bang functions return an error" do
      assert ReadOnlyFormat.write_string(graph()) == {:error, @error}
      assert ReadOnlyFormat.write_file(graph(), "foo.ttl") == {:error, @error}
    end

    test "bang and stream functions raise the error" do
      message = "test_read_only does not support writing"

      assert_raise UnsupportedCapabilityError, message, fn ->
        ReadOnlyFormat.write_string!(graph())
      end

      assert_raise UnsupportedCapabilityError, message, fn ->
        ReadOnlyFormat.write_stream(graph())
      end

      assert_raise UnsupportedCapabilityError, message, fn ->
        ReadOnlyFormat.write_file!(graph(), "foo")
      end
    end
  end

  describe "stream functions of a format without streaming" do
    test "read_stream/2" do
      assert Turtle.read_stream([""]) ==
               {:error, %UnsupportedCapabilityError{format: Turtle, capability: :read_stream}}

      assert DatasetFormat.read_stream([""]) ==
               {:error,
                %UnsupportedCapabilityError{format: DatasetFormat, capability: :read_stream}}
    end

    test "read_stream!/2" do
      assert_raise UnsupportedCapabilityError,
                   "Turtle does not support reading from streams",
                   fn -> Turtle.read_stream!([""]) end
    end

    test "write_stream/2" do
      assert_raise UnsupportedCapabilityError,
                   "TriG does not support writing to streams",
                   fn -> TriG.write_stream(graph()) end
    end
  end
end
