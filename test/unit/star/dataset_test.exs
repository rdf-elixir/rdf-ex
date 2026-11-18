defmodule RDF.Star.Dataset.Test do
  use RDF.Test.Case

  test "add/3" do
    dataset =
      dataset()
      |> Dataset.add({statement(), EX.ap1(), EX.AO1})
      |> Dataset.add({statement(), EX.ap2(), "foo", EX.Graph})
      |> Dataset.add({statement(), EX.ap3(), statement(), EX.Graph})

    assert dataset_includes_statement?(dataset, {statement(), EX.ap1(), RDF.iri(EX.AO1)})

    assert dataset_includes_statement?(
             dataset,
             {statement(), EX.ap2(), ~L"foo", RDF.iri(EX.Graph)}
           )

    assert dataset_includes_statement?(
             dataset,
             {statement(), EX.ap3(), statement(), RDF.iri(EX.Graph)}
           )
  end

  test "put/3" do
    dataset =
      dataset()
      |> Dataset.put({statement(), EX.ap1(), EX.AO1})
      |> Dataset.put({statement(), EX.ap2(), "foo", EX.Graph})
      |> Dataset.put({statement(), EX.ap3(), EX.AO3})

    refute dataset_includes_statement?(dataset, {statement(), EX.ap1(), RDF.iri(EX.AO1)})
    assert dataset_includes_statement?(dataset, {statement(), EX.ap3(), RDF.iri(EX.AO3)})

    assert dataset_includes_statement?(
             dataset,
             {statement(), EX.ap2(), ~L"foo", RDF.iri(EX.Graph)}
           )
  end

  test "delete/3" do
    assert Dataset.delete(dataset_with_annotation(), annotation_description()) == dataset()
  end

  test ":filter_star opt on statements/1" do
    assert dataset()
           |> Dataset.put(statement())
           |> Dataset.put(statement(), graph: EX.Graph)
           |> Dataset.put({statement(), EX.ap1(), EX.AO1})
           |> Dataset.put({statement(), EX.ap2(), "foo", EX.Graph})
           |> Dataset.put({statement(), EX.ap3(), EX.AO3})
           |> Dataset.statements(filter_star: true) ==
             dataset()
             |> Dataset.put(statement())
             |> Dataset.put(statement(), graph: EX.Graph)
             |> Dataset.statements()
  end

  describe "has_star_statements?/1" do
    test "when no quoted triples exist" do
      refute Dataset.has_star_statements?(dataset())

      refute dataset()
             |> Dataset.put(statement())
             |> Dataset.put(statement(), graph: EX.Graph)
             |> Dataset.has_star_statements?()
    end

    test "quoted triples in the default graph" do
      assert Dataset.has_star_statements?(dataset_with_annotation())

      assert dataset()
             |> Dataset.put(statement(), graph: EX.Graph)
             |> Dataset.put(description_with_quoted_triple_object())
             |> Dataset.has_star_statements?()
    end

    test "quoted triples in a named graph" do
      assert dataset()
             |> Dataset.put(statement())
             |> Dataset.put({statement(), EX.ap(), EX.ao(), EX.Graph})
             |> Dataset.has_star_statements?()

      assert dataset()
             |> Dataset.put(statement())
             |> Dataset.put(description_with_quoted_triple_object(), graph: EX.Graph)
             |> Dataset.has_star_statements?()
    end
  end

  describe "without_star_statements/1" do
    test "when no quoted triples exist" do
      assert Dataset.without_star_statements(dataset()) == dataset()

      dataset =
        dataset()
        |> Dataset.put(statement())
        |> Dataset.put(statement(), graph: EX.Graph)

      assert Dataset.without_star_statements(dataset) == dataset
    end

    test "removes the statements with quoted triples from all graphs" do
      assert dataset()
             |> Dataset.put(statement())
             |> Dataset.put(statement(), graph: EX.Graph)
             |> Dataset.add({statement(), EX.ap(), EX.ao()})
             |> Dataset.add(description_with_quoted_triple_object(), graph: EX.Graph)
             |> Dataset.without_star_statements() ==
               dataset()
               |> Dataset.put(statement())
               |> Dataset.put(statement(), graph: EX.Graph)
    end

    test "removes the graphs which consisted of such statements only" do
      assert dataset()
             |> Dataset.put(statement())
             |> Dataset.add({statement(), EX.ap(), EX.ao(), EX.Graph})
             |> Dataset.without_star_statements() ==
               Dataset.put(dataset(), statement())

      assert Dataset.without_star_statements(dataset_with_annotation()) == dataset()
    end

    test "keeps graphs which were empty before" do
      dataset = Dataset.add(dataset(), Graph.new(name: EX.Graph))

      assert Dataset.without_star_statements(dataset) == dataset
    end
  end
end
