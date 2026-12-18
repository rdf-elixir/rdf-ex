defmodule RDF.Serialization.ErrorsTest do
  use ExUnit.Case

  alias RDF.Serialization.{
    EncodeError,
    InvalidEncodingError,
    NamedGraphsUnsupportedError,
    ParseError,
    RDFStarUnsupportedError,
    UnknownFormatError,
    UnsupportedCapabilityError
  }

  test "ParseError" do
    assert Exception.message(%ParseError{format: RDF.Turtle, line: 3, description: "foo"}) ==
             "Turtle parse error on line 3: foo"

    assert Exception.message(%ParseError{format: RDF.NQuads, description: "foo"}) ==
             "N-Quads parse error: foo"

    assert Exception.message(%ParseError{line: 3, description: "foo"}) ==
             "parse error on line 3: foo"
  end

  test "EncodeError" do
    assert Exception.message(%EncodeError{format: RDF.Turtle, description: "foo"}) ==
             "Turtle encode error: foo"

    assert Exception.message(%EncodeError{description: "foo"}) == "encode error: foo"
  end

  test "InvalidEncodingError" do
    assert Exception.message(%InvalidEncodingError{format: RDF.Turtle}) ==
             "the Turtle input is not valid UTF-8"

    assert Exception.message(%InvalidEncodingError{format: RDF.NTriples, offset: 30}) ==
             "the N-Triples input is not valid UTF-8 (invalid byte sequence at offset 30)"

    assert Exception.message(%InvalidEncodingError{offset: 30}) ==
             "the input is not valid UTF-8 (invalid byte sequence at offset 30)"
  end

  test "UnknownFormatError" do
    assert Exception.message(%UnknownFormatError{}) ==
             "unable to detect serialization format: no format specified"

    assert Exception.message(%UnknownFormatError{name: :foo}) ==
             "unable to detect serialization format: no available format for name :foo"

    assert Exception.message(%UnknownFormatError{iri: RDF.iri("http://example.com/foo")}) ==
             "unable to detect serialization format: no available format for IRI ~I<http://example.com/foo>"

    assert Exception.message(%UnknownFormatError{
             name: "foo",
             media_type: "text/foo",
             extension: "foo",
             iri: "http://example.com/foo",
             file: "bar.foo"
           }) ==
             "unable to detect serialization format: no available format for " <>
               ~s[name "foo", media type "text/foo", extension "foo", ] <>
               ~s[IRI "http://example.com/foo", file name "bar.foo"]
  end

  test "UnsupportedCapabilityError" do
    for {capability, description} <- [
          read: "reading",
          write: "writing",
          read_stream: "reading from streams",
          write_stream: "writing to streams"
        ] do
      assert Exception.message(%UnsupportedCapabilityError{
               format: RDF.TriG,
               capability: capability
             }) == "TriG does not support #{description}"
    end

    assert Exception.message(%UnsupportedCapabilityError{
             format: RDF.NQuads,
             capability: :write_stream,
             option: :sort
           }) == "N-Quads does not support writing to streams with the :sort option"
  end

  test "NamedGraphsUnsupportedError" do
    assert Exception.message(%NamedGraphsUnsupportedError{format: RDF.Turtle}) ==
             "Turtle can not represent the named graphs of the given dataset. " <>
               "Use the option `on_named_graphs: :merge` to write the union of all graphs."
  end

  test "RDFStarUnsupportedError" do
    assert Exception.message(%RDFStarUnsupportedError{format: RDF.Test.GraphFormat}) ==
             "Test Graph Format can not represent the quoted triples of the given data. " <>
               "Remove them with `without_star_statements/1` when the loss is intended."
  end
end
