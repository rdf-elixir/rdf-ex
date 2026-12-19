# Loads the benchmark harness.
#
# Every suite requires this file, since the `mix bench` alias loads nothing but
# the CLI, and so that a suite also runs directly with
# `mix run bench/<area>/<suite>.exs`. The suites of a dependent package get here
# through a `bench/support/setup.exs` of their own (see `bench/README.md`).

Code.require_file(Path.expand("generators.ex", __DIR__))
Code.require_file(Path.expand("report.ex", __DIR__))
Code.require_file(Path.expand("bench.ex", __DIR__))
