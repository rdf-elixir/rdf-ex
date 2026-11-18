defmodule RDF.Star.TriG.EncoderTest do
  use RDF.Test.Case

  alias RDF.TriG

  test "blank nodes with a description in quoted triples" do
    RDF.dataset([
      {{~B"b", EX.p(), EX.o()}, EX.q(), EX.z(), EX.Graph},
      {~B"b", EX.q(), EX.o2(), EX.Graph}
    ])
    |> assert_lossless_encoding("""
    @prefix : <http://example.com/> .

    GRAPH :Graph {
        _:b
            :q :o2 .

        << _:b :p :o >>
            :q :z .
    }
    """)

    # on object position
    RDF.dataset([
      {{EX.s(), EX.p(), ~B"b"}, EX.q(), EX.z(), EX.Graph},
      {~B"b", EX.q(), EX.o2(), EX.Graph}
    ])
    |> assert_lossless_encoding("""
    @prefix : <http://example.com/> .

    GRAPH :Graph {
        _:b
            :q :o2 .

        << :s :p _:b >>
            :q :z .
    }
    """)

    # as the head of a list
    RDF.dataset([
      {{~B"b", EX.p(), EX.o()}, EX.q(), EX.z(), EX.Graph},
      {~B"b", RDF.first(), 1, EX.Graph},
      {~B"b", RDF.rest(), RDF.nil(), EX.Graph}
    ])
    |> assert_lossless_encoding(
      """
      @prefix : <http://example.com/> .
      @prefix rdf: <#{NS.RDF.__base_iri__()}> .

      GRAPH :Graph {
          _:b
              rdf:first 1 ;
              rdf:rest () .

          << _:b :p :o >>
              :q :z .
      }
      """,
      nil: EX,
      rdf: NS.RDF
    )

    # in another graph
    RDF.dataset([
      {{~B"b", EX.p(), EX.o()}, EX.q(), EX.z()},
      {~B"b", EX.q(), EX.o2(), EX.Graph}
    ])
    |> assert_lossless_encoding("""
    @prefix : <http://example.com/> .

    << _:b :p :o >>
        :q :z .

    GRAPH :Graph {
        _:b
            :q :o2 .
    }
    """)
  end

  test "blank nodes in nested quoted triples" do
    RDF.dataset([
      {{{~B"b", EX.p(), EX.o()}, EX.p(), EX.o()}, EX.q(), EX.z(), EX.Graph},
      {~B"b", EX.q(), EX.o2(), EX.Graph}
    ])
    |> assert_lossless_encoding("""
    @prefix : <http://example.com/> .

    GRAPH :Graph {
        _:b
            :q :o2 .

        << << _:b :p :o >> :p :o >>
            :q :z .
    }
    """)

    RDF.dataset([
      {EX.s(), EX.q(), {EX.s1(), EX.p(), {EX.s2(), EX.p(), ~B"b"}}},
      {~B"b", EX.q(), EX.o2(), EX.Graph}
    ])
    |> assert_lossless_encoding("""
    @prefix : <http://example.com/> .

    :s
        :q << :s1 :p << :s2 :p _:b >> >> .

    GRAPH :Graph {
        _:b
            :q :o2 .
    }
    """)
  end

  test "nested quoted triples on subject position" do
    dataset =
      RDF.dataset([
        {{{EX.s(), EX.p(), EX.o()}, EX.p(), EX.o()}, EX.q(), EX.z(), EX.Graph},
        {{EX.s(), EX.p(), EX.o2()}, EX.q(), EX.z(), EX.Graph}
      ])

    assert (encoded = TriG.Encoder.encode!(dataset, prefixes: [nil: EX])) ==
             """
             @prefix : <http://example.com/> .

             GRAPH :Graph {
                 << :s :p :o2 >>
                     :q :z .

                 << << :s :p :o >> :p :o >>
                     :q :z .
             }
             """

    assert Dataset.equal?(TriG.read_string!(encoded), dataset)
  end

  test "annotations of statements with blank nodes" do
    RDF.dataset([
      {~B"b", EX.p(), EX.o(), EX.Graph},
      {{~B"b", EX.p(), EX.o()}, EX.q(), EX.z(), EX.Graph}
    ])
    |> assert_lossless_encoding("""
    @prefix : <http://example.com/> .

    GRAPH :Graph {
        _:b
            :p :o {| :q :z |} .
    }
    """)
  end

  defp assert_lossless_encoding(dataset, expected, prefixes \\ [nil: EX]),
    do: assert_lossless_encoding(dataset, TriG, expected, prefixes: prefixes)
end
