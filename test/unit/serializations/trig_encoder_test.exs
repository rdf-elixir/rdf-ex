defmodule RDF.TriG.EncoderTest do
  use ExUnit.Case, async: false

  alias RDF.TriG

  doctest TriG.Encoder

  alias RDF.{Dataset, Graph}
  alias RDF.NS
  alias RDF.NS.{RDFS, OWL}

  import RDF.Sigils
  import RDF.Namespace.IRI
  import RDF.Test.Assertions
  import RDF.Test.Case, only: [assert_lossless_encoding: 4]

  use RDF.Vocabulary.Namespace

  defvocab EX, base_iri: "http://example.org/#", terms: [], strict: false

  describe "serializing a dataset" do
    test "an empty dataset is serialized to an empty string" do
      assert TriG.Encoder.encode!(Dataset.new(), prefixes: %{}) == ""
    end

    test "an empty named graph" do
      dataset = Graph.new(name: EX.Graph) |> Dataset.new()

      assert (encoded = TriG.Encoder.encode!(dataset, prefixes: %{})) ==
               """
               GRAPH <http://example.org/#Graph> {
               }
               """

      assert Dataset.equal?(TriG.read_string!(encoded), dataset)
    end

    test "default graph only" do
      assert TriG.Encoder.encode!(
               Dataset.new([
                 {EX.S1, EX.p1(), EX.O1},
                 {EX.S1, EX.p1(), EX.O2},
                 {EX.S1, EX.p2(), EX.O3},
                 {EX.S2, EX.p3(), EX.O4}
               ]),
               prefixes: %{}
             ) ==
               """
               <http://example.org/#S1>
                   <http://example.org/#p1> <http://example.org/#O1>, <http://example.org/#O2> ;
                   <http://example.org/#p2> <http://example.org/#O3> .

               <http://example.org/#S2>
                   <http://example.org/#p3> <http://example.org/#O4> .
               """
    end

    test "one named graph only" do
      assert TriG.Encoder.encode!(
               Dataset.new([
                 {EX.S1, EX.p1(), EX.O1, EX.Graph},
                 {EX.S1, EX.p1(), EX.O2, EX.Graph},
                 {EX.S1, EX.p2(), EX.O3, EX.Graph},
                 {EX.S2, EX.p3(), EX.O4, EX.Graph}
               ]),
               prefixes: %{}
             ) ==
               """
               GRAPH <http://example.org/#Graph> {
                   <http://example.org/#S1>
                       <http://example.org/#p1> <http://example.org/#O1>, <http://example.org/#O2> ;
                       <http://example.org/#p2> <http://example.org/#O3> .

                   <http://example.org/#S2>
                       <http://example.org/#p3> <http://example.org/#O4> .
               }
               """
    end

    test "multiple graphs" do
      assert TriG.Encoder.encode!(
               Dataset.new([
                 {EX.S1, EX.p1(), EX.O1, EX.Graph1},
                 {EX.S1, EX.p1(), EX.O2, EX.Graph2},
                 {EX.S1, EX.p2(), EX.O3, EX.Graph2},
                 {EX.S2, EX.p3(), EX.O4}
               ]),
               prefixes: %{}
             ) ==
               """
               <http://example.org/#S2>
                   <http://example.org/#p3> <http://example.org/#O4> .

               GRAPH <http://example.org/#Graph1> {
                   <http://example.org/#S1>
                       <http://example.org/#p1> <http://example.org/#O1> .
               }

               GRAPH <http://example.org/#Graph2> {
                   <http://example.org/#S1>
                       <http://example.org/#p1> <http://example.org/#O2> ;
                       <http://example.org/#p2> <http://example.org/#O3> .
               }
               """
    end

    test "statements and graph names with prefixed names" do
      assert TriG.Encoder.encode!(
               Dataset.new([
                 {EX.S1, EX.p1(), EX.O1, EX.Graph},
                 {EX.S1, EX.p1(), EX.O2, EX.Graph},
                 {EX.S1, EX.p2(), EX.O3},
                 {EX.S2, EX.p3(), EX.O4}
               ]),
               prefixes: %{
                 ex: EX,
                 xsd: NS.XSD
               }
             ) ==
               """
               @prefix ex: <#{to_string(EX.__base_iri__())}> .
               @prefix xsd: <http://www.w3.org/2001/XMLSchema#> .

               ex:S1
                   ex:p2 ex:O3 .

               ex:S2
                   ex:p3 ex:O4 .

               GRAPH ex:Graph {
                   ex:S1
                       ex:p1 ex:O1, ex:O2 .
               }
               """
    end

    test "when no prefixes are given, the prefixes from the given graph are used" do
      assert TriG.Encoder.encode!(
               Dataset.new([
                 Graph.new(
                   [
                     {EX.S1, EX.p1(), EX.O1},
                     {EX.S1, EX.p1(), EX.O2}
                   ],
                   name: EX.Graph,
                   prefixes: %{
                     "": EX
                   }
                 ),
                 Graph.new(
                   [
                     {EX.S1, EX.p2(), NS.XSD.integer()},
                     {EX.S2, EX.p3(), EX.O4}
                   ],
                   prefixes: [
                     xsd: NS.XSD
                   ]
                 )
               ])
             ) ==
               """
               @prefix : <#{to_string(EX.__base_iri__())}> .
               @prefix xsd: <http://www.w3.org/2001/XMLSchema#> .

               :S1
                   :p2 xsd:integer .

               :S2
                   :p3 :O4 .

               GRAPH :Graph {
                   :S1
                       :p1 :O1, :O2 .
               }
               """
    end

    test "with base_iri" do
      assert TriG.Encoder.encode!(
               Dataset.new([
                 {EX.S1, EX.p1(), EX.O1},
                 Graph.new(
                   [
                     {EX.S1, EX.p1(), EX.O1},
                     {EX.S1, EX.p1(), EX.O2}
                   ],
                   name: EX.Graph,
                   base_iri: EX.other()
                 )
               ]),
               prefixes: %{},
               base_iri: EX
             ) ==
               """
               @base <#{to_string(EX.__base_iri__())}> .

               <S1>
                   <p1> <O1> .

               GRAPH <Graph> {
                   <S1>
                       <p1> <O1>, <O2> .
               }
               """
    end

    test ":implicit_base option" do
      assert TriG.Encoder.encode!(
               Dataset.new([
                 {EX.S1, EX.p1(), EX.O1},
                 {EX.S1, EX.p1(), EX.O1, EX.Graph},
                 {EX.S1, EX.p1(), EX.O2, EX.Graph}
               ]),
               base_iri: EX,
               prefixes: %{},
               implicit_base: true
             ) ==
               """
               <S1>
                   <p1> <O1> .

               GRAPH <Graph> {
                   <S1>
                       <p1> <O1>, <O2> .
               }
               """
    end

    test ":base_description with a base IRI" do
      assert TriG.Encoder.encode!(
               Dataset.new([{EX.S1, EX.p1(), EX.O1, EX.Graph}]),
               base_iri: EX,
               prefixes: %{},
               base_description: %{EX.P2 => [EX.O2, EX.O3]}
             ) ==
               """
               @base <#{to_string(EX.__base_iri__())}> .

               <>
                   <P2> <O2>, <O3> .

               GRAPH <Graph> {
                   <S1>
                       <p1> <O1> .
               }
               """
    end

    test ":base_description without a base IRI" do
      assert Graph.new([{EX.S1, EX.p1(), EX.O1}], name: EX.Graph, prefixes: %{ex: EX})
             |> Dataset.new()
             |> TriG.Encoder.encode!(base_description: %{EX.P2 => [EX.O2, EX.O3]}) ==
               """
               @prefix ex: <#{to_string(EX.__base_iri__())}> .

               <>
                   ex:P2 ex:O2, ex:O3 .

               GRAPH ex:Graph {
                   ex:S1
                       ex:p1 ex:O1 .
               }
               """
    end

    test "when no prefixes are given and no prefixes are in the given graph the default_prefixes are used" do
      assert TriG.Encoder.encode!(Dataset.new({EX.S, EX.p(), NS.XSD.string(), EX.Graph})) ==
               """
               @prefix rdf: <#{to_string(RDF.__base_iri__())}> .
               @prefix rdfs: <#{to_string(RDFS.__base_iri__())}> .
               @prefix xsd: <#{to_string(NS.XSD.__base_iri__())}> .

               GRAPH <http://example.org/#Graph> {
                   <http://example.org/#S>
                       <http://example.org/#p> xsd:string .
               }
               """
    end

    test "statements with literals" do
      assert TriG.Encoder.encode!(
               Dataset.new([
                 {EX.S1, EX.p1(), ~L"foo", EX.Graph},
                 {EX.S1, EX.p1(), ~L"foo"en, EX.Graph},
                 {EX.S2, EX.p2(), RDF.literal("strange things", datatype: EX.custom()), EX.Graph}
               ]),
               prefixes: %{}
             ) ==
               """
               GRAPH <http://example.org/#Graph> {
                   <http://example.org/#S1>
                       <http://example.org/#p1> "foo"@en, "foo" .

                   <http://example.org/#S2>
                       <http://example.org/#p2> "strange things"^^<#{EX.custom()}> .
               }
               """
    end

    test "statements with blank nodes" do
      assert TriG.Encoder.encode!(
               Dataset.new([
                 {EX.S1, EX.p1(), [RDF.bnode(1), RDF.bnode("foo"), RDF.bnode(:bar)]},
                 {EX.S2, EX.p1(), [RDF.bnode(1), RDF.bnode("foo"), RDF.bnode(:bar)], EX.Graph}
               ]),
               prefixes: %{}
             ) ==
               """
               <http://example.org/#S1>
                   <http://example.org/#p1> _:b1, _:bar, _:foo .

               GRAPH <http://example.org/#Graph> {
                   <http://example.org/#S2>
                       <http://example.org/#p1> _:b1, _:bar, _:foo .
               }
               """
    end

    test "blank node cycles" do
      assert TriG.Encoder.encode!(
               Dataset.new([{~B<foo>, EX.p(), ~B<foo>}]),
               prefixes: %{}
             ) ==
               """
               _:foo
                   <http://example.org/#p> _:foo .
               """

      assert TriG.Encoder.encode!(
               Dataset.new([{~B<foo>, EX.p(), ~B<foo>, EX.Graph}]),
               prefixes: %{}
             ) ==
               """
               GRAPH <http://example.org/#Graph> {
                   _:foo
                       <http://example.org/#p> _:foo .
               }
               """

      assert TriG.Encoder.encode!(
               Dataset.new([
                 {~B<foo>, EX.p(), ~B<bar>, EX.Graph},
                 {~B<bar>, EX.p(), ~B<foo>, EX.Graph}
               ]),
               prefixes: %{}
             ) ==
               """
               GRAPH <http://example.org/#Graph> {
                   _:bar
                       <http://example.org/#p> _:foo .

                   _:foo
                       <http://example.org/#p> _:bar .
               }
               """

      assert TriG.Encoder.encode!(
               Dataset.new([{~B<foo>, EX.p(), ~B<bar>, EX.Graph}, {~B<bar>, EX.p(), ~B<foo>}]),
               prefixes: %{}
             ) ==
               """
               _:bar
                   <http://example.org/#p> _:foo .

               GRAPH <http://example.org/#Graph> {
                   _:foo
                       <http://example.org/#p> _:bar .
               }
               """

      # the cycle is already interrupted at _:bar and _:baz, which occur in both graphs
      Dataset.new([
        {~B<foo>, EX.p(), ~B<bar>, EX.Graph},
        {~B<bar>, EX.p(), ~B<baz>},
        {~B<baz>, EX.p(), ~B<foo>, EX.Graph}
      ])
      |> assert_lossless_encoding("""
      _:bar
          <http://example.org/#p> _:baz .

      GRAPH <http://example.org/#Graph> {
          _:baz
              <http://example.org/#p> [
                  <http://example.org/#p> _:bar
              ] .
      }
      """)

      assert TriG.Encoder.encode!(
               Dataset.new([
                 {~B<foo>, EX.p1(), ~B<bar>, EX.Graph},
                 {~B<bar>, EX.p2(), ~B<baz>, EX.Graph},
                 {~B<baz>, EX.p3(), ~B<bar>}
               ]),
               prefixes: %{}
             ) ==
               """
               _:baz
                   <http://example.org/#p3> _:bar .

               GRAPH <http://example.org/#Graph> {
                   _:bar
                       <http://example.org/#p2> _:baz .

                   [
                       <http://example.org/#p1> _:bar
                   ] .
               }
               """
    end

    test "blank nodes occurring in multiple graphs" do
      # referenced once, but described in another graph
      Dataset.new([
        {EX.S, EX.p(), ~B<b>},
        {~B<b>, EX.q(), EX.O, EX.Graph}
      ])
      |> assert_lossless_encoding("""
      <http://example.org/#S>
          <http://example.org/#p> _:b .

      GRAPH <http://example.org/#Graph> {
          _:b
              <http://example.org/#q> <http://example.org/#O> .
      }
      """)

      Dataset.new([
        {EX.S, EX.p(), ~B<b>, EX.Graph1},
        {~B<b>, EX.q(), EX.O, EX.Graph2}
      ])
      |> assert_lossless_encoding("""
      GRAPH <http://example.org/#Graph1> {
          <http://example.org/#S>
              <http://example.org/#p> _:b .
      }

      GRAPH <http://example.org/#Graph2> {
          _:b
              <http://example.org/#q> <http://example.org/#O> .
      }
      """)

      # referenced once and described in both graphs
      Dataset.new([
        {EX.S, EX.p(), ~B<b>},
        {~B<b>, EX.q(), EX.O1},
        {~B<b>, EX.q(), EX.O2, EX.Graph}
      ])
      |> assert_lossless_encoding("""
      <http://example.org/#S>
          <http://example.org/#p> _:b .

      _:b
          <http://example.org/#q> <http://example.org/#O1> .

      GRAPH <http://example.org/#Graph> {
          _:b
              <http://example.org/#q> <http://example.org/#O2> .
      }
      """)

      # unreferenced and described in both graphs
      Dataset.new([
        {~B<b>, EX.q(), EX.O1},
        {~B<b>, EX.q(), EX.O2, EX.Graph}
      ])
      |> assert_lossless_encoding("""
      _:b
          <http://example.org/#q> <http://example.org/#O1> .

      GRAPH <http://example.org/#Graph> {
          _:b
              <http://example.org/#q> <http://example.org/#O2> .
      }
      """)

      # referenced multiple times
      Dataset.new([
        {EX.S, EX.p(), ~B<b>},
        {EX.S, EX.q(), ~B<b>},
        {~B<b>, EX.q(), EX.O, EX.Graph}
      ])
      |> assert_lossless_encoding("""
      <http://example.org/#S>
          <http://example.org/#p> _:b ;
          <http://example.org/#q> _:b .

      GRAPH <http://example.org/#Graph> {
          _:b
              <http://example.org/#q> <http://example.org/#O> .
      }
      """)
    end

    test "blank nodes as graph names" do
      # which is also referenced in its graph
      Dataset.new([{EX.S, EX.p(), ~B<g>, ~B<g>}])
      |> assert_lossless_encoding("""
      GRAPH _:g {
          <http://example.org/#S>
              <http://example.org/#p> _:g .
      }
      """)

      # which is also described in another graph
      Dataset.new([
        {~B<g>, EX.q(), EX.O},
        {EX.S, EX.p(), EX.O, ~B<g>}
      ])
      |> assert_lossless_encoding("""
      _:g
          <http://example.org/#q> <http://example.org/#O> .

      GRAPH _:g {
          <http://example.org/#S>
              <http://example.org/#p> <http://example.org/#O> .
      }
      """)
    end

    test "rdf:nil as graph name" do
      # is not rendered as an empty list, which is not allowed there
      Dataset.new([{EX.S, EX.p(), RDF.nil(), RDF.nil()}])
      |> assert_lossless_encoding(
        """
        @prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .

        GRAPH rdf:nil {
            <http://example.org/#S>
                <http://example.org/#p> () .
        }
        """,
        prefixes: %{rdf: NS.RDF}
      )
    end

    test "deeply embedded blank node descriptions" do
      assert TriG.Encoder.encode!(
               Dataset.new([
                 {~B<foo>, EX.p1(), ~B<bar>, EX.Graph},
                 {~B<bar>, EX.p2(), ~B<baz>, EX.Graph},
                 {~B<baz>, EX.p3(), 42, EX.Graph}
               ]),
               prefixes: %{}
             ) ==
               """
               GRAPH <http://example.org/#Graph> {
                   [
                       <http://example.org/#p1> [
                           <http://example.org/#p2> [
                               <http://example.org/#p3> 42
                           ]
                       ]
                   ] .
               }
               """
    end

    test "ordering of descriptions" do
      assert TriG.Encoder.encode!(
               Dataset.new([
                 {EX.__base_iri__(), RDF.type(), OWL.Ontology},
                 {EX.S1, RDF.type(), EX.O},
                 {EX.S2, RDF.type(), RDFS.Class},
                 {EX.S3, RDF.type(), RDF.Property},
                 {EX.__base_iri__(), RDF.type(), OWL.Ontology, EX.Graph},
                 {EX.S1, RDF.type(), EX.O, EX.Graph},
                 {EX.S2, RDF.type(), RDFS.Class, EX.Graph},
                 {EX.S3, RDF.type(), RDF.Property, EX.Graph}
               ]),
               base_iri: EX,
               prefixes: %{
                 rdf: RDF,
                 rdfs: RDFS,
                 owl: OWL
               }
             ) ==
               """
               @base <#{to_string(EX.__base_iri__())}> .

               @prefix owl: <#{to_string(OWL.__base_iri__())}> .
               @prefix rdf: <#{to_string(RDF.__base_iri__())}> .
               @prefix rdfs: <#{to_string(RDFS.__base_iri__())}> .

               <>
                   a owl:Ontology .

               <S2>
                   a rdfs:Class .

               <S1>
                   a <O> .

               <S3>
                   a rdf:Property .

               GRAPH <Graph> {
                   <>
                       a owl:Ontology .

                   <S2>
                       a rdfs:Class .

                   <S1>
                       a <O> .

                   <S3>
                       a rdf:Property .
               }
               """
    end

    test "ordering of named graphs" do
      Dataset.new([
        {EX.S, EX.p(), 1, ~B<a>},
        {EX.S, EX.p(), 2, EX.Graph2},
        {EX.S, EX.p(), 3, ~B<b>},
        {EX.S, EX.p(), 4, EX.Graph1},
        {EX.S, EX.p(), 5}
      ])
      |> assert_lossless_encoding("""
      <http://example.org/#S>
          <http://example.org/#p> 5 .

      GRAPH <http://example.org/#Graph1> {
          <http://example.org/#S>
              <http://example.org/#p> 4 .
      }

      GRAPH <http://example.org/#Graph2> {
          <http://example.org/#S>
              <http://example.org/#p> 2 .
      }

      GRAPH _:a {
          <http://example.org/#S>
              <http://example.org/#p> 1 .
      }

      GRAPH _:b {
          <http://example.org/#S>
              <http://example.org/#p> 3 .
      }
      """)

      # with more graphs than a map keeps sorted on any OTP version
      names = Enum.map(10..59, &"http://example.org/#Graph#{&1}")

      encoded =
        names
        |> Enum.map(&{EX.S, EX.p(), EX.O, &1})
        |> Dataset.new()
        |> TriG.Encoder.encode!(prefixes: %{})

      assert Regex.scan(~r/GRAPH <(.*)>/, encoded, capture: :all_but_first) ==
               Enum.map(names, &[&1])
    end

    test ":sort_graphs option" do
      dataset =
        Dataset.new([
          {EX.S, EX.p(), 1, EX.Graph1},
          {EX.S, EX.p(), [1, 2, 3], EX.Graph2},
          {EX.S, EX.p(), [1, 2], ~B<g>}
        ])

      # with an ordering function
      assert_lossless_encoding(
        dataset,
        """
        GRAPH <http://example.org/#Graph2> {
            <http://example.org/#S>
                <http://example.org/#p> 1, 2, 3 .
        }

        GRAPH _:g {
            <http://example.org/#S>
                <http://example.org/#p> 1, 2 .
        }

        GRAPH <http://example.org/#Graph1> {
            <http://example.org/#S>
                <http://example.org/#p> 1 .
        }
        """,
        prefixes: %{},
        sort_graphs: &(Graph.triple_count(&1) >= Graph.triple_count(&2))
      )

      # true is the default
      assert TriG.write_string!(dataset, sort_graphs: true) == TriG.write_string!(dataset)

      # false keeps the order of the graphs in the dataset, which is not sorted for this many
      dataset = Dataset.new(Enum.map(10..59, &{EX.S, EX.p(), EX.O, "http://example.org/##{&1}"}))
      names = dataset |> Dataset.named_graphs() |> Enum.map(&to_string(&1.name))
      encoded = TriG.write_string!(dataset, prefixes: %{}, sort_graphs: false)

      assert Regex.scan(~r/GRAPH <(.*)>/, encoded, capture: :all_but_first) ==
               Enum.map(names, &[&1])

      refute names == Enum.sort(names)
      assert TriG.read_string!(encoded) == dataset

      assert_raise NimbleOptions.ValidationError, fn ->
        TriG.write_string(dataset, sort_graphs: :desc)
      end
    end

    test ":directive_style option" do
      assert TriG.Encoder.encode!(Dataset.new({EX.S, RDFS.subClassOf(), EX.O, EX.Graph}),
               prefixes: %{rdfs: RDFS.__base_iri__()},
               base_iri: EX,
               directive_style: :turtle
             ) ==
               """
               @base <#{to_string(EX.__base_iri__())}> .

               @prefix rdfs: <#{to_string(RDFS.__base_iri__())}> .

               GRAPH <Graph> {
                   <S>
                       rdfs:subClassOf <O> .
               }
               """

      assert TriG.Encoder.encode!(Dataset.new({EX.S, RDFS.subClassOf(), EX.O}),
               prefixes: %{rdfs: RDFS.__base_iri__()},
               base_iri: EX,
               directive_style: :sparql
             ) ==
               """
               BASE <#{to_string(EX.__base_iri__())}>

               PREFIX rdfs: <#{to_string(RDFS.__base_iri__())}>

               <S>
                   rdfs:subClassOf <O> .
               """
    end

    test ":content option" do
      opts = [
        prefixes: %{rdfs: RDFS},
        base_iri: EX
      ]

      dataset =
        Dataset.new([
          {EX.S, RDFS.subClassOf(), EX.O},
          {EX.S1, EX.p1(), EX.O1, EX.Graph}
        ])

      assert TriG.Encoder.encode!(dataset, Keyword.merge(opts, content: :triples)) ==
               """
               <S>
                   rdfs:subClassOf <O> .

               GRAPH <Graph> {
                   <S1>
                       <p1> <O1> .
               }
               """

      assert TriG.Encoder.encode!(dataset, Keyword.merge(opts, content: :graphs)) ==
               """
               <S>
                   rdfs:subClassOf <O> .

               GRAPH <Graph> {
                   <S1>
                       <p1> <O1> .
               }
               """

      assert TriG.Encoder.encode!(dataset, Keyword.merge(opts, content: :default_graph)) ==
               """
               <S>
                   rdfs:subClassOf <O> .
               """

      assert TriG.Encoder.encode!(dataset, Keyword.merge(opts, content: :named_graphs)) ==
               """
               GRAPH <Graph> {
                   <S1>
                       <p1> <O1> .
               }
               """

      assert TriG.Encoder.encode!(
               dataset,
               Keyword.merge(opts, content: [:named_graphs, "\n", :default_graph])
             ) ==
               """
               GRAPH <Graph> {
                   <S1>
                       <p1> <O1> .
               }

               <S>
                   rdfs:subClassOf <O> .
               """

      assert TriG.Encoder.encode!(dataset, Keyword.merge(opts, content: :prefixes)) ==
               """
               @prefix rdfs: <#{to_string(RDFS.__base_iri__())}> .
               """

      assert TriG.Encoder.encode!(dataset, Keyword.merge(opts, content: :base)) ==
               """
               @base <#{to_string(EX.__base_iri__())}> .
               """

      assert TriG.Encoder.encode!(
               dataset,
               Keyword.merge(opts, content: :directives, directive_style: :sparql)
             ) ==
               """
               BASE <#{to_string(EX.__base_iri__())}>

               PREFIX rdfs: <#{to_string(RDFS.__base_iri__())}>
               """

      assert TriG.Encoder.encode!(
               dataset,
               Keyword.merge(opts,
                 content: [
                   "# === HEADER ===\n\n",
                   :directives,
                   "\n# === NAMED GRAPHS ===\n\n",
                   :named_graphs,
                   "\n# === DEFAULT GRAPH ===\n\n",
                   :default_graph
                 ],
                 directive_style: :sparql
               )
             ) ==
               """
               # === HEADER ===

               BASE <#{to_string(EX.__base_iri__())}>

               PREFIX rdfs: <#{to_string(RDFS.__base_iri__())}>

               # === NAMED GRAPHS ===

               GRAPH <Graph> {
                   <S1>
                       <p1> <O1> .
               }

               # === DEFAULT GRAPH ===

               <S>
                   rdfs:subClassOf <O> .
               """

      assert_raise RuntimeError, "unknown TriG document element: :undefined", fn ->
        TriG.Encoder.encode!(dataset, content: :undefined)
      end
    end

    test ":indent option" do
      graph =
        Dataset.new([
          {EX.S, RDFS.subClassOf(), EX.O},
          {RDF.bnode("foo"), EX.p(), EX.O2, EX.Graph}
        ])

      assert TriG.Encoder.encode!(graph,
               indent: 2,
               prefixes: %{rdfs: RDFS},
               base_iri: EX
             ) ==
               """
                 @base <#{to_string(EX.__base_iri__())}> .

                 @prefix rdfs: <#{to_string(RDFS.__base_iri__())}> .

                 <S>
                     rdfs:subClassOf <O> .

                 GRAPH <Graph> {
                     [
                         <p> <O2>
                     ] .
                 }
               """
    end

    test "serializing a dataset with a pathological graph with an empty description" do
      description = RDF.description(EX.S)

      dataset =
        %Graph{Graph.new() | descriptions: %{description.subject => description}}
        |> Dataset.new()

      assert_raise Graph.EmptyDescriptionError, fn ->
        TriG.Encoder.encode!(dataset)
      end
    end
  end

  test "serializing a graph" do
    graph = EX.S |> EX.p(EX.O) |> RDF.graph()

    assert TriG.write_string!(graph) ==
             graph |> Dataset.new() |> TriG.Encoder.encode!()
  end

  test "serializing a description" do
    description = EX.S |> EX.p(EX.O)

    assert TriG.write_string!(description) ==
             description |> Dataset.new() |> TriG.Encoder.encode!()
  end

  describe "lists" do
    test "should generate literal list" do
      TriG.read_string!(
        ~s[@prefix ex: <http://example.com/> . GRAPH ex:Graph { ex:a ex:b ( "apple" "banana" ) . }]
      )
      |> assert_serialization(
        prefixes: %{ex: ~I<http://example.com/>},
        matches: [
          {~r[ex:a\s+ex:b\s+\("apple" "banana"\)\s+\.], "doesn't include the list as a TriG list"}
        ]
      )
    end

    test "should generate empty list" do
      TriG.read_string!(~s[@prefix ex: <http://example.com/> . GRAPH ex:Graph { ex:a ex:b () . }])
      |> assert_serialization(
        prefixes: %{ex: ~I<http://example.com/>},
        matches: [
          {~r[ex:a\s+ex:b\s+\(\)\s+\.], "doesn't include the list as a TriG list"}
        ]
      )
    end

    test "should generate empty list as subject" do
      TriG.read_string!(~s[@prefix ex: <http://example.com/> . () ex:a ex:b .])
      |> assert_serialization(
        prefixes: %{ex: ~I<http://example.com/>},
        matches: [
          {~r[\(\)\s+ex:a\s+ex:b\s+\.], "doesn't include the list as a TriG list"}
        ]
      )
    end

    test "should generate list as subject" do
      TriG.read_string!(~s[@prefix ex: <http://example.com/> . (ex:a) ex:b ex:c .])
      |> assert_serialization(
        prefixes: %{ex: ~I<http://example.com/>},
        matches: [
          {~r[\(ex:a\)\s+ex:b\s+ex:c\s+\.], "doesn't include the list as a TriG list"}
        ]
      )
    end

    test "should generate list of empties" do
      graph =
        TriG.read_string!(~s{@prefix ex: <http://example.com/> . [ex:listOf2Empties (() ())] .})

      serialization =
        assert_serialization(graph,
          prefixes: %{ex: ~I<http://example.com/>},
          matches: [
            {~r[\[\s*ex:listOf2Empties \(\(\) \(\)\)\s\]\s+\.],
             "doesn't include the list as a TriG list"}
          ]
        )

      refute String.contains?(serialization, to_string(RDF.first())),
             ~s[output\n\n#{serialization}\n\ncontains #{to_string(RDF.first())}]

      refute String.contains?(serialization, to_string(RDF.rest())),
             ~s[output\n\n#{serialization}\n\ncontains #{to_string(RDF.rest())}]
    end

    test "should generate list anon" do
      TriG.read_string!(
        ~s{@prefix ex: <http://example.com/> . [ex:twoAnons ([a ex:mother] [a ex:father])] .}
      )
      |> assert_serialization(
        prefixes: %{ex: ~I<http://example.com/>},
        matches: [
          {~r[\[\s*ex:twoAnons \(\[\s*a ex:mother\s*\]\s+\[\s*a ex:father\s*\]\s*\)\s*\]\s+\.],
           "doesn't include the list as a TriG list"}
        ]
      )
    end

    test "when one of the list nodes is referenced in other statements the whole list is not represented as a TriG list structure" do
      Dataset.new(
        ~B<Foo>
        |> RDF.first(EX.Foo)
        |> RDF.rest(~B<Bar>)
      )
      |> Dataset.add(
        ~B<Bar>
        |> RDF.first(EX.Bar)
        |> RDF.rest(RDF.nil())
      )
      |> Dataset.add({EX.Baz, EX.quux(), ~B<Bar>, EX.Graph})
      |> assert_serialization(
        prefixes: %{ex: EX.__base_iri__()},
        # TODO: provide a positive match
        neg_matches: [
          {~r[\(\s*ex:Foo\s+ex:Bar\s*\)], "does include the list as a TriG list"}
        ]
      )
    end

    test "when given an invalid list" do
      Graph.new(
        ~B<Foo>
        |> RDF.first(1)
        |> RDF.rest(EX.Foo)
      )
      |> assert_serialization(
        prefixes: %{ex: ~I<http://example.com/>},
        # TODO: provide a positive match
        neg_matches: [
          {~r[\[\s*_:Foo \(\(\) \(\)\)\]\s+\.], "does include the invalid list as a TriG list"}
        ]
      )
    end

    test "a list without other statements about its head" do
      dataset =
        Dataset.new([
          {~B<l1>, RDF.first(), 1, EX.Graph},
          {~B<l1>, RDF.rest(), ~B<l2>, EX.Graph},
          {~B<l2>, RDF.first(), 2, EX.Graph},
          {~B<l2>, RDF.rest(), RDF.nil(), EX.Graph}
        ])

      assert_lossless_encoding(
        dataset,
        """
        @prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .

        GRAPH <http://example.org/#Graph> {
            [
                rdf:first 1 ;
                rdf:rest (2)
            ] .
        }
        """,
        prefixes: %{rdf: NS.RDF}
      )

      assert (encoded =
                TriG.Encoder.encode!(dataset,
                  typed_standalone_lists: true,
                  prefixes: %{rdf: NS.RDF}
                )) ==
               """
               @prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .

               GRAPH <http://example.org/#Graph> {
                   (1 2)
                       a rdf:List .
               }
               """

      assert_rdf_isomorphic TriG.read_string!(encoded),
                            Dataset.add(dataset, {~B<l1>, RDF.type(), RDF.List, EX.Graph})
    end

    test "a list which is referenced from another graph" do
      Dataset.new([
        {EX.S, EX.p(), ~B<l1>},
        {~B<l1>, RDF.first(), 1, EX.Graph},
        {~B<l1>, RDF.rest(), ~B<l2>, EX.Graph},
        {~B<l2>, RDF.first(), 2, EX.Graph},
        {~B<l2>, RDF.rest(), RDF.nil(), EX.Graph}
      ])
      |> assert_lossless_encoding(
        """
        @prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .

        <http://example.org/#S>
            <http://example.org/#p> _:l1 .

        GRAPH <http://example.org/#Graph> {
            _:l1
                rdf:first 1 ;
                rdf:rest (2) .
        }
        """,
        prefixes: %{rdf: NS.RDF}
      )
    end

    test "a list which is spread over multiple graphs" do
      Dataset.new([
        {EX.S, EX.p(), ~B<l1>},
        {~B<l1>, RDF.first(), 1},
        {~B<l1>, RDF.rest(), ~B<l2>},
        {~B<l2>, RDF.first(), 2, EX.Graph},
        {~B<l2>, RDF.rest(), RDF.nil(), EX.Graph}
      ])
      |> assert_lossless_encoding(
        """
        @prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .

        <http://example.org/#S>
            <http://example.org/#p> [
                rdf:first 1 ;
                rdf:rest _:l2
            ] .

        GRAPH <http://example.org/#Graph> {
            _:l2
                rdf:first 2 ;
                rdf:rest () .
        }
        """,
        prefixes: %{rdf: NS.RDF}
      )
    end

    test "a list with a node which is also described in another graph" do
      Dataset.new([
        {EX.S, EX.p(), ~B<l1>},
        {~B<l1>, RDF.first(), 1},
        {~B<l1>, RDF.rest(), RDF.nil()},
        {~B<l1>, EX.q(), EX.O, EX.Graph}
      ])
      |> assert_lossless_encoding(
        """
        @prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .

        <http://example.org/#S>
            <http://example.org/#p> _:l1 .

        _:l1
            rdf:first 1 ;
            rdf:rest () .

        GRAPH <http://example.org/#Graph> {
            _:l1
                <http://example.org/#q> <http://example.org/#O> .
        }
        """,
        prefixes: %{rdf: NS.RDF}
      )
    end

    test "a cyclic list with a node which is labeled without being referenced multiple times" do
      # since it occurs in another graph too
      Dataset.new([
        {~B<l1>, EX.p(), EX.O},
        {~B<l1>, RDF.first(), 1, EX.Graph},
        {~B<l1>, RDF.rest(), ~B<l2>, EX.Graph},
        {~B<l2>, RDF.first(), 2, EX.Graph},
        {~B<l2>, RDF.rest(), ~B<l1>, EX.Graph}
      ])
      |> assert_lossless_encoding(
        """
        @prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .

        _:l1
            <http://example.org/#p> <http://example.org/#O> .

        GRAPH <http://example.org/#Graph> {
            _:l1
                rdf:first 1 ;
                rdf:rest [
                    rdf:first 2 ;
                    rdf:rest _:l1
                ] .
        }
        """,
        prefixes: %{rdf: NS.RDF}
      )

      # since it is used as a graph name
      Dataset.new([
        {EX.S, EX.p(), EX.O, ~B<l1>},
        {~B<l1>, RDF.first(), 1, EX.Graph},
        {~B<l1>, RDF.rest(), ~B<l2>, EX.Graph},
        {~B<l2>, RDF.first(), 2, EX.Graph},
        {~B<l2>, RDF.rest(), ~B<l1>, EX.Graph}
      ])
      |> assert_lossless_encoding(
        """
        @prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .

        GRAPH <http://example.org/#Graph> {
            _:l1
                rdf:first 1 ;
                rdf:rest [
                    rdf:first 2 ;
                    rdf:rest _:l1
                ] .
        }

        GRAPH _:l1 {
            <http://example.org/#S>
                <http://example.org/#p> <http://example.org/#O> .
        }
        """,
        prefixes: %{rdf: NS.RDF}
      )
    end

    test "a list with other statements about its nodes" do
      # about the head, independently of the order in which the descriptions are visited
      for head <- [~B<a>, ~B<z>] do
        Dataset.new([
          {EX.S, EX.p(), head, EX.Graph},
          {head, RDF.first(), 1, EX.Graph},
          {head, RDF.rest(), RDF.nil(), EX.Graph},
          {head, EX.extra(), "x", EX.Graph}
        ])
        |> assert_lossless_encoding(
          """
          @prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .

          GRAPH <http://example.org/#Graph> {
              <http://example.org/#S>
                  <http://example.org/#p> [
                      <http://example.org/#extra> "x" ;
                      rdf:first 1 ;
                      rdf:rest ()
                  ] .
          }
          """,
          prefixes: %{rdf: NS.RDF}
        )
      end

      # ... which changes with the size of the graph
      for count <- [30, 31] do
        dataset =
          Dataset.new(
            [
              {EX.S, EX.p(), ~B<l1>, EX.Graph},
              {~B<l1>, RDF.first(), 1, EX.Graph},
              {~B<l1>, RDF.rest(), RDF.nil(), EX.Graph},
              {~B<l1>, EX.extra(), "x", EX.Graph}
            ] ++
              for i <- 1..count do
                {RDF.iri(EX.__base_iri__() <> "s#{i}"), EX.p(), EX.O, EX.Graph}
              end
          )

        encoded = TriG.Encoder.encode!(dataset, prefixes: %{rdf: NS.RDF})

        assert String.contains?(encoded, """
                   <http://example.org/#S>
                       <http://example.org/#p> [
                           <http://example.org/#extra> "x" ;
                           rdf:first 1 ;
                           rdf:rest ()
                       ] .
               """)

        assert_rdf_isomorphic TriG.read_string!(encoded), dataset
      end

      # about an inner node
      list = [
        {~B<l1>, RDF.first(), 1, EX.Graph},
        {~B<l1>, RDF.rest(), ~B<l2>, EX.Graph},
        {~B<l2>, RDF.first(), 2, EX.Graph},
        {~B<l2>, RDF.rest(), RDF.nil(), EX.Graph},
        {~B<l2>, EX.extra(), "x", EX.Graph}
      ]

      Dataset.new([{EX.S, EX.p(), ~B<l1>, EX.Graph} | list])
      |> assert_lossless_encoding(
        """
        @prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .

        GRAPH <http://example.org/#Graph> {
            <http://example.org/#S>
                <http://example.org/#p> [
                    rdf:first 1 ;
                    rdf:rest [
                        <http://example.org/#extra> "x" ;
                        rdf:first 2 ;
                        rdf:rest ()
                    ]
                ] .
        }
        """,
        prefixes: %{rdf: NS.RDF}
      )

      Dataset.new(list)
      |> assert_lossless_encoding(
        """
        @prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .

        GRAPH <http://example.org/#Graph> {
            [
                rdf:first 1 ;
                rdf:rest [
                    <http://example.org/#extra> "x" ;
                    rdf:first 2 ;
                    rdf:rest ()
                ]
            ] .
        }
        """,
        prefixes: %{rdf: NS.RDF}
      )
    end
  end

  test ":line_prefix option" do
    assert TriG.Encoder.encode!(
             Dataset.new([
               {EX.S1, EX.p1(), EX.O1, EX.Graph},
               {EX.S1, EX.p1(), EX.O2, EX.Graph},
               {EX.S1, EX.p2(), EX.O3},
               {EX.S2, EX.p3(), EX.O4}
             ]),
             prefixes: %{},
             line_prefix: fn
               :triple, {_, term_to_iri(EX.p2()), _}, nil -> "T1 "
               :triple, {term_to_iri(EX.S2), _, _}, nil -> "T2 "
               :triple, {_, _, term_to_iri(EX.O1)}, term_to_iri(EX.Graph) -> "T3 "
               :graph, term_to_iri(EX.Graph), _ -> "NG "
               :description, term_to_iri(EX.S1), nil -> "D1 "
               :description, term_to_iri(EX.S2), nil -> "D2 "
               :description, term_to_iri(EX.S1), term_to_iri(EX.Graph) -> "D3 "
               _, _, _ -> "   "
             end
           ) ==
             """
             D1 <http://example.org/#S1>
             T1     <http://example.org/#p2> <http://example.org/#O3> .

             D2 <http://example.org/#S2>
             T2     <http://example.org/#p3> <http://example.org/#O4> .

             NG GRAPH <http://example.org/#Graph> {
             D3     <http://example.org/#S1>
             T3         <http://example.org/#p1> <http://example.org/#O1> ;
                        <http://example.org/#p1> <http://example.org/#O2> .
                }
             """

    assert TriG.Encoder.encode!(
             Dataset.new(
               [
                 {~B<foo>, EX.p1(), ~B<bar>},
                 {~B<bar>, EX.p2(), ~B<baz>},
                 {~B<baz>, EX.p2(), EX.O},
                 {~B<baz>, EX.p3(), [42, 23]}
               ],
               graph: EX.Graph
             ),
             prefixes: %{ex: EX},
             line_prefix: fn
               :graph, term_to_iri(EX.Graph), _ -> "NG        "
               :triple, {s, _p, _o}, term_to_iri(EX.Graph) -> "T-<#{s}> "
               :description, subject, term_to_iri(EX.Graph) -> "D-<#{subject}> "
               :closing, _, _ -> String.duplicate(" ", 10)
             end
           ) ==
             """
             @prefix ex: <http://example.org/#> .

             NG        GRAPH ex:Graph {
             D-<_:foo>     [
             T-<_:foo>         ex:p1 [
             T-<_:bar>             ex:p2 [
             T-<_:baz>                 ex:p2 ex:O ;
             T-<_:baz>                 ex:p3 23 ;
             T-<_:baz>                 ex:p3 42
                                   ]
                               ]
                           ] .
                       }
             """
  end

  defp assert_lossless_encoding(dataset, expected, opts \\ [prefixes: %{}]),
    do: assert_lossless_encoding(dataset, TriG, expected, opts)

  defp assert_serialization(dataset, opts) do
    prefixes = Keyword.get(opts, :prefixes, %{})
    base_iri = Keyword.get(opts, :base_iri)
    matches = Keyword.get(opts, :matches, [])
    neg_matches = Keyword.get(opts, :neg_matches, [])

    assert {:ok, serialized} = TriG.write_string(dataset, prefixes: prefixes, base_iri: base_iri)

    matches
    |> Stream.map(fn
      {pattern, message} ->
        {pattern, ~s[output\n\n#{serialized}\n\n#{message}]}

      pattern ->
        {pattern, ~s[output\n\n#{serialized}\n\ndoesn't include #{inspect(pattern)}]}
    end)
    |> Enum.each(fn
      {%Regex{} = pattern, message} ->
        assert Regex.match?(pattern, serialized), message

      {contents, message} ->
        assert String.contains?(serialized, contents), message
    end)

    neg_matches
    |> Stream.map(fn
      {pattern, message} ->
        {pattern, ~s[output\n\n#{serialized}\n\n#{message}]}

      pattern ->
        {pattern, ~s[output\n\n#{serialized}\n\ndoes include #{inspect(pattern)}]}
    end)
    |> Enum.each(fn
      {%Regex{} = pattern, message} ->
        refute Regex.match?(pattern, serialized), message

      {contents, message} ->
        refute String.contains?(serialized, contents), message
    end)

    serialized
  end
end
