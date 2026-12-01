defmodule ASDF.FuzzTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias ASDF.Error

  @base Path.expand("../fixtures/int32_block.asdf", __DIR__)

  property "mutated files return ok or ASDF.Error and do not raise" do
    base = File.read!(@base)

    check all(binary <- mutations(base), max_runs: 60) do
      case exercise(binary) do
        :ok ->
          :ok

        {:raised, error, binary} ->
          save_regression(binary)
          flunk(inspect(error, limit: 8))
      end
    end
  end

  test "a yamerl function-clause input is an ASDF error" do
    path = Path.expand("../fixtures/regressions/yamerl-flow-scalar.asdf", __DIR__)
    assert {:error, %Error{reason: :yaml_syntax}} = ASDF.open({:binary, File.read!(path)})
  end

  test "halting a stream closes only the stream descriptor" do
    before = length(Port.list())
    assert {:ok, handle} = ASDF.open(@base)
    assert {:ok, stream} = ASDF.stream(handle, ["data"])
    assert [1] = Enum.take(stream, 1)
    assert {:ok, _} = ASDF.tree(handle)
    assert :ok = ASDF.close(handle)
    assert {:error, %Error{reason: :closed}} = ASDF.info(handle)
    assert length(Port.list()) <= before
  end

  defp mutations(base) do
    size = byte_size(base)

    StreamData.one_of([
      StreamData.bind(StreamData.integer(0..(size - 1)), fn index ->
        StreamData.map(StreamData.byte(), fn byte -> replace(base, index, byte) end)
      end),
      StreamData.map(StreamData.integer(0..size), fn length -> binary_part(base, 0, length) end),
      StreamData.map(StreamData.binary(max_length: 32), fn extra -> base <> extra end)
    ])
  end

  defp replace(base, index, byte) do
    head = binary_part(base, 0, index)
    tail = binary_part(base, index + 1, byte_size(base) - index - 1)
    head <> <<byte>> <> tail
  end

  defp exercise(binary) do
    with {:ok, handle} <- ASDF.open({:binary, binary}),
         {:ok, _} <- ASDF.info(handle),
         {:ok, _} <- ASDF.tree(handle) do
      ASDF.close(handle)
      :ok
    else
      {:error, %Error{}} -> :ok
      other -> {:raised, other, binary}
    end
  rescue
    error -> {:raised, error, binary}
  catch
    kind, reason -> {:raised, {kind, reason}, binary}
  end

  defp save_regression(binary) do
    dir = Path.expand("../fixtures/regressions", __DIR__)
    File.mkdir_p!(dir)
    name = "crash-#{System.unique_integer([:positive])}.asdf"
    File.write!(Path.join(dir, name), binary)
  end
end
