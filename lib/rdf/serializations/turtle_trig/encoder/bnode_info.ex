defmodule RDF.TurtleTriG.Encoder.BnodeInfo do
  @moduledoc !"""
             Decides how the blank nodes of the encoded data are rendered, in two stages:

             1. the evidence is collected in a single pass over the data
             2. the rendering of every blank node is derived from the complete evidence

             Keeping the stages apart is what makes the result independent of the order
             in which the descriptions are visited.
             """

  alias RDF.{BlankNode, Description, Graph, Dataset}

  defstruct [:bnode_types, :list_nodes]

  @rdf_first RDF.Utils.Bootstrapping.rdf_iri("first")
  @rdf_rest RDF.Utils.Bootstrapping.rdf_iri("rest")
  @rdf_nil RDF.Utils.Bootstrapping.rdf_iri("nil")

  @no_evidence %{
    # the number of references of a blank node, i.e. of its occurrences in object
    # position and inside of quoted triples; subject occurrences are not counted,
    # since a blank node which only occurs as a subject can still be rendered with
    # the square bracket syntax
    refs: %{},
    # the blank node in whose description a blank node is referenced
    parents: %{},
    # the blank nodes occurring inside of quoted triples
    quoted: [],
    # the graph a blank node occurs in or `:multiple` (datasets only)
    graphs: %{},
    # the blank nodes used as graph names (datasets only)
    graph_names: [],
    # the descriptions of the blank nodes with a rdf:first and a rdf:rest
    list_candidates: %{}
  }

  def new(data) do
    evidence = collect(data)
    bnode_types = classify(evidence, data)

    %__MODULE__{
      bnode_types: bnode_types,
      list_nodes: list_nodes(evidence.list_candidates, bnode_types)
    }
  end

  # A blank node is rendered
  #
  # - `:labeled`, i.e. with its label on all occurrences
  # - `:inline`, i.e. as a blank node property list or a collection on the object position of its only reference
  # - `:unreferenced`, i.e. as the subject of a blank node property list or a collection
  def bnode_type(%__MODULE__{bnode_types: bnode_types}, %BlankNode{} = bnode),
    do: Map.get(bnode_types, bnode, :unreferenced)

  def valid_list_node?(%__MODULE__{list_nodes: list_nodes}, bnode),
    do: is_map_key(list_nodes, bnode)

  def list_values(%__MODULE__{list_nodes: list_nodes}, head), do: values(head, list_nodes)

  defp values(@rdf_nil, _), do: []

  defp values(list_node, list_nodes) do
    {first, rest} = Map.fetch!(list_nodes, list_node)
    [first | values(rest, list_nodes)]
  end

  ############################################################################
  # Evidence collection

  defp collect(%Dataset{} = dataset) do
    dataset
    |> Dataset.graphs()
    |> Enum.reduce(@no_evidence, fn %Graph{name: graph_name} = graph, evidence ->
      evidence
      |> collect_graph_name(graph_name)
      |> collect(graph, graph_name)
    end)
  end

  # `false` instead of a graph name means that the occurrences don't have to be
  # tracked, since there is just one graph (`nil` is the name of the default graph)
  defp collect(%Graph{} = graph), do: collect(@no_evidence, graph, false)

  defp collect(evidence, %Graph{} = graph, graph_name) do
    graph
    |> Graph.descriptions()
    |> Enum.reduce(evidence, &collect_description(&2, &1, graph_name))
  end

  defp collect_graph_name(evidence, %BlankNode{} = bnode),
    do: %{evidence | graph_names: [bnode | evidence.graph_names]}

  defp collect_graph_name(evidence, _), do: evidence

  defp collect_description(evidence, %Description{subject: subject} = description, graph_name) do
    evidence
    |> collect_subject(subject, description, graph_name)
    |> collect_objects(Map.values(description.predications), [], subject, graph_name)
  end

  defp collect_subject(evidence, %BlankNode{} = bnode, description, graph_name) do
    evidence = collect_occurrence(evidence, bnode, graph_name)

    case description.predications do
      %{@rdf_first => _, @rdf_rest => _} ->
        %{evidence | list_candidates: Map.put(evidence.list_candidates, bnode, description)}

      _ ->
        evidence
    end
  end

  defp collect_subject(evidence, {_, _, _} = quoted_triple, _, graph_name),
    do: collect_quoted_triple(evidence, quoted_triple, graph_name)

  defp collect_subject(evidence, _, _, _), do: evidence

  # This is the hot path of the collection: it visits the objects of every statement,
  # of which only the blank nodes and quoted triples are of interest. The objects are
  # given as the maps of the objects of every predicate and the objects of the map
  # which is currently processed.
  defp collect_objects(
         evidence,
         object_maps,
         [%BlankNode{} = bnode | objects],
         subject,
         graph_name
       ) do
    evidence
    |> collect_object(bnode, subject, graph_name)
    |> collect_objects(object_maps, objects, subject, graph_name)
  end

  defp collect_objects(evidence, object_maps, [{_, _, _} = quoted | objects], subject, graph_name) do
    evidence
    |> collect_quoted_triple(quoted, graph_name)
    |> collect_objects(object_maps, objects, subject, graph_name)
  end

  defp collect_objects(evidence, object_maps, [_ | objects], subject, graph_name),
    do: collect_objects(evidence, object_maps, objects, subject, graph_name)

  defp collect_objects(evidence, [objects | object_maps], [], subject, graph_name),
    do: collect_objects(evidence, object_maps, Map.keys(objects), subject, graph_name)

  defp collect_objects(evidence, [], [], _, _), do: evidence

  defp collect_object(evidence, bnode, subject, graph_name) do
    evidence =
      evidence
      |> collect_reference(bnode)
      |> collect_occurrence(bnode, graph_name)

    case subject do
      %BlankNode{} -> %{evidence | parents: Map.put(evidence.parents, bnode, subject)}
      _ -> evidence
    end
  end

  defp collect_quoted_triple(evidence, {subject, _, object}, graph_name) do
    evidence
    |> collect_quoted_term(subject, graph_name)
    |> collect_quoted_term(object, graph_name)
  end

  defp collect_quoted_term(evidence, %BlankNode{} = bnode, graph_name) do
    evidence =
      evidence
      |> collect_reference(bnode)
      |> collect_occurrence(bnode, graph_name)

    %{evidence | quoted: [bnode | evidence.quoted]}
  end

  defp collect_quoted_term(evidence, {_, _, _} = quoted_triple, graph_name),
    do: collect_quoted_triple(evidence, quoted_triple, graph_name)

  defp collect_quoted_term(evidence, _, _), do: evidence

  defp collect_reference(evidence, bnode),
    do: %{evidence | refs: Map.update(evidence.refs, bnode, 1, &(&1 + 1))}

  defp collect_occurrence(evidence, _, false), do: evidence

  defp collect_occurrence(%{graphs: graphs} = evidence, bnode, graph_name) do
    case graphs do
      %{^bnode => ^graph_name} -> evidence
      %{^bnode => _} -> %{evidence | graphs: Map.put(graphs, bnode, :multiple)}
      _ -> %{evidence | graphs: Map.put(graphs, bnode, graph_name)}
    end
  end

  ############################################################################
  # Classification

  # The result contains the blank nodes which are rendered `:labeled` or `:inline`.
  # All other blank nodes are unreferenced.
  #
  # A blank node which is referenced once must be labeled nonetheless, when the
  # anonymous form can't cover all of its occurrences:
  #
  # - when it occurs in multiple graphs, since an anonymous form denotes a new
  #   blank node wherever it is used
  # - when it is used as a graph name, which is always rendered as a label
  # - when it occurs inside of a quoted triple and has a description, since a
  #   quoted triple can contain a label or `[]`, but no description
  # - when it would be nested in itself
  defp classify(evidence, data) do
    evidence.refs
    |> Map.new(fn
      {bnode, 1} -> {bnode, :inline}
      {bnode, _} -> {bnode, :labeled}
    end)
    |> label(for {bnode, :multiple} <- evidence.graphs, do: bnode)
    |> label(evidence.graph_names)
    |> label(Enum.filter(evidence.quoted, &described?(data, evidence.graphs, &1)))
    |> label_cycles(evidence.parents)
  end

  defp label(bnode_types, bnodes),
    do: Enum.reduce(bnodes, bnode_types, &Map.put(&2, &1, :labeled))

  defp described?(%Graph{} = graph, _, bnode), do: Graph.describes?(graph, bnode)

  defp described?(%Dataset{} = dataset, graphs, bnode) do
    case graphs do
      # is labeled anyway
      %{^bnode => :multiple} -> false
      %{^bnode => graph_name} -> dataset |> Dataset.graph(graph_name) |> Graph.describes?(bnode)
    end
  end

  # Labels the members of the cycles consisting solely of blank nodes which would
  # be rendered inline otherwise. A cycle through a blank node which is labeled for
  # another reason is already interrupted there.
  defp label_cycles(bnode_types, parents) do
    {bnode_types, _} =
      Enum.reduce(parents, {bnode_types, %{}}, fn {bnode, _}, {bnode_types, visited} ->
        label_cycle(bnode, parents, bnode_types, visited, [])
      end)

    bnode_types
  end

  defp label_cycle(bnode, parents, bnode_types, visited, path) do
    case visited do
      %{^bnode => :done} ->
        {bnode_types, done(visited, path)}

      %{^bnode => :on_path} ->
        cycle = [bnode | Enum.take_while(path, &(&1 != bnode))]
        {label(bnode_types, cycle), done(visited, path)}

      _ ->
        with %{^bnode => :inline} <- bnode_types,
             %{^bnode => parent} <- parents do
          visited = Map.put(visited, bnode, :on_path)
          label_cycle(parent, parents, bnode_types, visited, [bnode | path])
        else
          _ -> {bnode_types, done(visited, [bnode | path])}
        end
    end
  end

  defp done(visited, path), do: Enum.reduce(path, visited, &Map.put(&2, &1, :done))

  # Determines the blank nodes which are rendered as part of a collection, with
  # their rdf:first and rdf:rest value.
  #
  # Since this is decided for every node on its own, the well-formed tail of a list
  # is rendered as a collection also when a preceding node can't be part of it.
  defp list_nodes(list_candidates, bnode_types) do
    list_candidates
    |> Enum.reduce(%{}, fn {bnode, _}, checked ->
      check_list_node(bnode, list_candidates, bnode_types, checked, [])
    end)
    |> Map.reject(fn {_, first_and_rest} -> is_nil(first_and_rest) end)
  end

  # Follows the rdf:rest values, since a blank node can only be part of a collection
  # when all of its successors are.
  #
  # The blank nodes on the current path are not tracked, since the walk can't run in
  # a circle: it only continues at blank nodes which are not labeled, while every
  # cycle of rdf:rest values contains a labeled one. Either one of its blank nodes is
  # labeled anyway, since it is referenced from elsewhere too and therefore multiple
  # times, or for another reason, e.g. since it occurs in multiple graphs. Or all of
  # them are inline candidates, in which case they are the members of a cycle of
  # blank nodes which `label_cycles/2` has labeled. So, this depends on the
  # classification being completed before.
  defp check_list_node(bnode, list_candidates, bnode_types, checked, path) do
    case checked do
      %{^bnode => first_and_rest} ->
        record(path, not is_nil(first_and_rest), checked)

      _ ->
        with %{^bnode => description} <- list_candidates,
             {_, rest} = first_and_rest <- list_node_shape(description, bnode_types[bnode]) do
          path = [{bnode, first_and_rest} | path]

          case rest do
            @rdf_nil -> record(path, true, checked)
            %BlankNode{} -> check_list_node(rest, list_candidates, bnode_types, checked, path)
            _ -> record(path, false, checked)
          end
        else
          _ -> record([{bnode, nil} | path], false, checked)
        end
    end
  end

  # records for the blank nodes on the path, whether they are part of a collection
  defp record(path, true, checked), do: Enum.into(path, checked)

  defp record(path, false, checked),
    do: Enum.reduce(path, checked, fn {bnode, _}, checked -> Map.put(checked, bnode, nil) end)

  # an inline rendered collection has no place for other statements about its nodes ...
  defp list_node_shape(%Description{predications: predications}, :inline)
       when map_size(predications) == 2,
       do: first_and_rest(predications)

  # ... while a collection on subject position is followed by them
  defp list_node_shape(%Description{predications: predications}, nil),
    do: first_and_rest(predications)

  defp list_node_shape(_, _), do: nil

  defp first_and_rest(%{@rdf_first => first, @rdf_rest => rest})
       when map_size(first) == 1 and map_size(rest) == 1 do
    {first |> Map.keys() |> hd(), rest |> Map.keys() |> hd()}
  end

  defp first_and_rest(_), do: nil
end
