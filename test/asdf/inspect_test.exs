defmodule ASDF.InspectTaskTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.Asdf.Inspect

  @path Path.expand("../fixtures/int32_block.asdf", __DIR__)

  test "prints versions, keys, and block sizes without the payload" do
    output = ExUnit.CaptureIO.capture_io(fn -> Inspect.run([@path]) end)

    assert output =~ "format 1.0.0"
    assert output =~ "standard 1.5.0"
    assert output =~ "data"
    assert output =~ "block 0"
    assert output =~ "used=12"
    assert output =~ "gnosis_context"
    refute output =~ <<1, 0, 0, 0, 2, 0, 0, 0, 3, 0, 0, 0>>
  end
end
