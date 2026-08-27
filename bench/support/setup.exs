# Loads the benchmark harness.
#
# The `mix bench` alias already requires the support modules, so this exists for
# running a suite directly with `mix run bench/<area>/<suite>.exs`.

Code.require_file(Path.expand("generators.ex", __DIR__))
Code.require_file(Path.expand("report.ex", __DIR__))
Code.require_file(Path.expand("bench.ex", __DIR__))
