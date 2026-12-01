# Measures open/info/tree and a full int32 decode on this machine.
# Run: mix run bench/read.exs
# The numbers are whatever Benchee prints. Do not copy them into this
# file by hand; quote a real run in docs/stages/stage-5.md.

path = Path.expand("../test/fixtures/int32_block.asdf", __DIR__)
bytes = File.stat!(path).size
{uname, 0} = System.cmd("uname", ["-sm"])

cpu =
  case :os.type() do
    {:unix, :darwin} ->
      {out, 0} = System.cmd("sysctl", ["-n", "machdep.cpu.brand_string"])
      String.trim(out)

    _ ->
      "unrecorded"
  end

IO.puts("fixture #{path}")
IO.puts("fixture_bytes #{bytes}")
IO.puts("elixir #{System.version()}")
IO.puts("otp #{System.otp_release()}")
IO.puts("os #{String.trim(uname)}")
IO.puts("cpu #{cpu}")

Benchee.run(
  %{
    "open info tree" => fn ->
      {:ok, handle} = ASDF.open(path)
      {:ok, _} = ASDF.info(handle)
      {:ok, _} = ASDF.tree(handle)
      ASDF.close(handle)
    end,
    "open and to_list" => fn ->
      {:ok, handle} = ASDF.open(path)
      {:ok, array} = ASDF.read(handle, ["data"])
      {:ok, _} = ASDF.Array.to_list(array)
      ASDF.close(handle)
    end
  },
  time: 1,
  memory_time: 0,
  print: [configuration: false]
)
