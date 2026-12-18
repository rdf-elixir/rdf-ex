import Config

config :rdf, :earl_formatter, author_iri: "http://marcelotto.net/#me"

config :rdf, turtle_trig_decoder_bnode_gen: :increment

# The formats for the tests of the registry of RDF.Serialization, in the order the tests
# of the collisions rely on.
config :rdf, additional_formats: [RDF.Test.RegisteredFormat, RDF.Test.CollidingFormat]
