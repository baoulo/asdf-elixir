defmodule ASDF.DoctestTest do
  use ExUnit.Case, async: false

  doctest ASDF
  doctest ASDF.Array
  doctest ASDF.Block
  doctest ASDF.Complex
  doctest ASDF.Error
  doctest ASDF.Float16
  doctest ASDF.Float32
  doctest ASDF.Handle
  doctest ASDF.Header
  doctest ASDF.Info
  doctest ASDF.Limits
  doctest ASDF.NDArray
  doctest ASDF.Registry
  doctest ASDF.Registry.Handler
  doctest ASDF.Schema
  doctest ASDF.Schema.Refs
  doctest ASDF.Sink
  doctest ASDF.Source
  doctest ASDF.Tagged
  doctest ASDF.Tree
  doctest ASDF.Warning
  doctest ASDF.Writer
  doctest ASDF.YAML
  doctest ASDF.YAML.Scalar
  doctest Mix.Tasks.Asdf.Inspect
  doctest Mix.Tasks.Tutorials.Check
end
