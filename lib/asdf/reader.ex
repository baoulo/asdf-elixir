defmodule ASDF.Reader do
  @moduledoc false

  alias ASDF.Error
  alias ASDF.Handle
  alias ASDF.Header
  alias ASDF.Info
  alias ASDF.Limits
  alias ASDF.Source
  alias ASDF.Tree
  alias ASDF.YAML

  @spec open(Path.t() | {:binary, binary()}, keyword()) :: {:ok, Handle.t()} | {:error, Error.t()}
  def open(source, opts) when is_list(opts) do
    with {:ok, limits} <- fetch_limits(opts),
         {:ok, mode} <- fetch_mode(opts),
         {:ok, opened} <- Source.open(source),
         {:ok, state} <- build(opened, limits, mode, opts) do
      {:ok, pid} = Agent.start_link(fn -> state end)
      {:ok, %Handle{pid: pid}}
    else
      {:error, %Error{}} = error -> error
    end
  end

  @spec close(Handle.t()) :: :ok
  def close(%Handle{pid: pid}) do
    if Process.alive?(pid) do
      source = Agent.get(pid, & &1.source)
      Source.close(source)
      Agent.stop(pid)
    end

    :ok
  end

  @spec info(Handle.t()) :: {:ok, Info.t()} | {:error, Error.t()}
  def info(%Handle{} = handle) do
    with_state(handle, fn state ->
      {:ok,
       %Info{
         format_version: state.header.format_version,
         standard_version: state.header.standard_version,
         tree_bytes: state.tree_bytes,
         block_count: nil,
         blocks_scanned: false,
         warnings: state.warnings,
         mode: state.mode,
         source: Source.label(state.source)
       }}
    end)
  end

  @spec tree(Handle.t()) :: {:ok, term()} | {:error, Error.t()}
  def tree(handle), do: with_state(handle, fn state -> {:ok, state.tree} end)

  @spec blocks(Handle.t()) :: {:ok, []} | {:error, Error.t()}
  def blocks(handle) do
    # Block headers are scanned in a later stage. An empty list here means
    # "not scanned", which `ASDF.Info.blocks_scanned` also says.
    with_state(handle, fn _state -> {:ok, []} end)
  end

  defp with_state(%Handle{pid: pid}, fun) do
    if Process.alive?(pid) do
      Agent.get(pid, fun)
    else
      Error.wrap(reason: :closed, message: "ASDF handle is closed")
    end
  catch
    :exit, _reason ->
      Error.wrap(reason: :closed, message: "ASDF handle is closed")
  end

  defp build(source, limits, mode, opts) do
    with {:ok, prefix} <- Source.pread(source, 0, min(source.size, header_budget(limits))),
         {:ok, header} <- Header.parse(prefix, limits: limits),
         {:ok, yaml, body_offset} <- Tree.locate(source, header.bytes, limits),
         {:ok, tree, warnings} <- decode_tree(yaml, limits, mode) do
      {:ok,
       %{
         source: source,
         header: header,
         tree: tree,
         limits: limits,
         mode: mode,
         tree_bytes: tree_bytes(yaml),
         body_offset: body_offset,
         allow_external: Keyword.get(opts, :allow_external, false) == true,
         validate: Keyword.get(opts, :validate, false) == true,
         warnings: warnings
       }}
    else
      {:error, %Error{} = error} ->
        Source.close(source)
        {:error, %{error | source: error.source || Source.label(source)}}
    end
  end

  defp decode_tree(nil, _limits, _mode), do: {:ok, nil, []}

  defp decode_tree(yaml, limits, mode) do
    YAML.parse(yaml, limits: limits, mode: mode)
  end

  defp tree_bytes(nil), do: 0
  defp tree_bytes(yaml), do: byte_size(yaml)

  defp header_budget(limits) do
    limits.max_header_line_bytes * (limits.max_comment_lines + 1)
  end

  defp fetch_limits(opts) do
    case Keyword.get(opts, :limits) do
      nil ->
        {:ok, Limits.default()}

      %Limits{} = limits ->
        {:ok, limits}

      other when is_list(other) ->
        Limits.new(other)

      other ->
        Error.wrap(
          reason: :invalid_limit,
          message: "limits must be a keyword list or %ASDF.Limits{}, got #{inspect(other)}"
        )
    end
  end

  defp fetch_mode(opts) do
    case Keyword.get(opts, :mode, :strict) do
      mode when mode in [:strict, :permissive] ->
        {:ok, mode}

      other ->
        Error.wrap(
          reason: :bad_mode,
          message: "mode must be :strict or :permissive, got #{inspect(other)}"
        )
    end
  end
end
