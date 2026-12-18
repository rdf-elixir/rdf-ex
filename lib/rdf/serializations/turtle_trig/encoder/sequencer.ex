defmodule RDF.TurtleTriG.Encoder.Sequencer do
  @moduledoc false

  alias RDF.{IRI, BlankNode, Description, Graph}

  @rdf_type RDF.Utils.Bootstrapping.rdf_iri("type")

  # Defines rdf:type of subjects to be serialized at the beginning of the encoded graph
  @top_classes [RDF.Utils.Bootstrapping.rdfs_iri("Class")]

  # Defines order of predicates at the beginning of a resource description
  @predicate_order [
    @rdf_type,
    RDF.Utils.Bootstrapping.rdfs_iri("label"),
    IRI.new("http://purl.org/dc/terms/title")
  ]
  @ordered_properties MapSet.new(@predicate_order)

  # The order of the graphs in the map of a dataset differs between OTP versions
  # and, since OTP 26, even between runs.
  def graphs(named_graphs, true), do: Enum.sort_by(named_graphs, &graph_order/1)
  def graphs(named_graphs, false), do: named_graphs
  def graphs(named_graphs, fun) when is_function(fun, 2), do: Enum.sort(named_graphs, fun)

  defp graph_order(%Graph{name: %IRI{value: value}}), do: {0, value}
  defp graph_order(%Graph{name: %BlankNode{value: value}}), do: {1, value}

  def descriptions(%Graph{} = graph, base_iri) do
    graph
    |> Graph.descriptions()
    |> descriptions(base_iri)
  end

  def descriptions(descriptions, base_iri) do
    group = Enum.group_by(descriptions, &description_group(&1, base_iri))

    ordered_descriptions =
      (@top_classes
       |> Stream.map(&group[&1])
       |> Stream.reject(&is_nil/1)
       |> Enum.flat_map(&sort_descriptions/1)) ++
        (group |> Map.get(:other, []) |> sort_descriptions())

    case group[:base] do
      [base] -> [base | ordered_descriptions]
      _ -> ordered_descriptions
    end
  end

  defp description_group(%{subject: base_iri}, base_iri), do: :base

  defp description_group(description, _) do
    if types = description.predications[@rdf_type] do
      Enum.find(@top_classes, :other, &Map.has_key?(types, &1))
    else
      :other
    end
  end

  defp sort_descriptions(descriptions), do: Enum.sort(descriptions, &description_order/2)

  defp description_order(%{subject: %IRI{}}, %{subject: %BlankNode{}}), do: true
  defp description_order(%{subject: %BlankNode{}}, %{subject: %IRI{}}), do: false
  defp description_order(%{subject: s1}, %{subject: s2}), do: term_order(s1, s2)

  # Quoted triples are ordered by their first differing component, which can be a quoted triple itself.
  defp term_order({s, p, o1}, {s, p, o2}), do: term_order(o1, o2)
  defp term_order({s, p1, _}, {s, p2, _}), do: term_order(p1, p2)
  defp term_order({s1, _, _}, {s2, _, _}), do: term_order(s1, s2)
  defp term_order({_, _, _}, _), do: false
  defp term_order(_, {_, _, _}), do: true
  defp term_order(term1, term2), do: to_string(term1) < to_string(term2)

  def predications(%Description{predications: predications}) do
    sorted_predications =
      @predicate_order
      |> Enum.map(fn predicate -> {predicate, predications[predicate]} end)
      |> Enum.reject(fn {_, objects} -> is_nil(objects) end)

    unsorted_predications =
      Enum.reject(predications, fn {predicate, _} ->
        MapSet.member?(@ordered_properties, predicate)
      end)

    sorted_predications ++ unsorted_predications
  end
end
