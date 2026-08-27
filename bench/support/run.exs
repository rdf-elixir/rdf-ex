# Runs the benchmark suites without the `mix bench` alias:
#
#     mix run bench/support/run.exs                 # list what is available
#     mix run bench/support/run.exs serialization   # run an area
#
# Needed wherever `mix.exs` doesn't carry the alias — most importantly when
# running the current suites against an older checkout to re-measure a baseline
# there.

Code.require_file(Path.expand("cli.ex", __DIR__))

RDF.Bench.CLI.main(System.argv())
