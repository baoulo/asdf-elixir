defmodule ASDF.Reader do
  @moduledoc false

  alias ASDF.Array
  alias ASDF.Block
  alias ASDF.Error
  alias ASDF.Handle
  alias ASDF.Header
  alias ASDF.Info
  alias ASDF.Limits
  alias ASDF.NDArray
  alias ASDF.Schema
  alias ASDF.Source
  alias ASDF.Tagged
  alias ASDF.Tree
  alias ASDF.YAML

  @doc false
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

  @doc false
  @spec close(Handle.t()) :: :ok
  def close(%Handle{pid: pid}) do
    if Process.alive?(pid) do
      source = Agent.get(pid, & &1.source)
      Source.close(source)
      Agent.stop(pid)
    end

    :ok
  end

  @doc false
  @spec info(Handle.t()) :: {:ok, Info.t()} | {:error, Error.t()}
  def info(%Handle{} = handle) do
    with_state(handle, fn state ->
      {:ok,
       %Info{
         format_version: state.header.format_version,
         standard_version: state.header.standard_version,
         tree_bytes: state.tree_bytes,
         block_count: length(state.blocks),
         blocks_scanned: true,
         warnings: state.warnings,
         mode: state.mode,
         source: Source.label(state.source)
       }}
    end)
  end

  @doc false
  @spec tree(Handle.t()) :: {:ok, term()} | {:error, Error.t()}
  def tree(handle), do: with_state(handle, fn state -> {:ok, state.tree} end)

  @doc false
  @spec blocks(Handle.t()) :: {:ok, [Block.t()]} | {:error, Error.t()}
  def blocks(handle) do
    with_state(handle, fn state -> {:ok, state.blocks} end)
  end

  @doc false
  @spec validate(Handle.t()) :: {:ok, [ASDF.Warning.t()]} | {:error, Error.t()}
  def validate(handle) do
    with_state(handle, fn state -> Schema.validate_tree(state.tree, state.mode) end)
  end

  @doc false
  @spec read(Handle.t(), [String.t() | non_neg_integer()]) :: {:ok, term()} | {:error, Error.t()}
  def read(handle, path) when is_list(path) do
    with_state(handle, fn state -> fetch_path(state.tree, path) end)
  end

  @doc false
  @spec stream(Handle.t(), [String.t() | non_neg_integer()]) ::
          {:ok, Enumerable.t()} | {:error, Error.t()}
  def stream(handle, path) when is_list(path) do
    with {:ok, node} <- read(handle, path),
         {:ok, array} <- as_array(node) do
      case Array.stream(array) do
        {:error, %Error{}} = error -> error
        stream -> {:ok, stream}
      end
    end
  end

  defp as_array(%Array{} = array), do: {:ok, array}

  defp as_array(_other) do
    Error.wrap(reason: :not_an_array, message: "path does not point at an ndarray")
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
         {:ok, tree, warnings} <- decode_tree(yaml, limits, mode),
         {:ok, blocks, block_warnings} <- Block.scan(source, body_offset, limits, mode),
         {:ok, tree} <- NDArray.interpret(tree, blocks, source),
         {:ok, schema_warnings} <- maybe_validate(tree, mode, opts) do
      {:ok,
       %{
         source: source,
         header: header,
         tree: tree,
         blocks: blocks,
         limits: limits,
         mode: mode,
         tree_bytes: tree_bytes(yaml),
         body_offset: body_offset,
         allow_external: Keyword.get(opts, :allow_external, false) == true,
         validate: Keyword.get(opts, :validate, false) == true,
         warnings: warnings ++ block_warnings ++ schema_warnings
       }}
    else
      {:error, %Error{} = error} ->
        Source.close(source)
        {:error, %{error | source: error.source || Source.label(source)}}
    end
  end

  defp maybe_validate(tree, mode, opts) do
    if Keyword.get(opts, :validate, false) == true do
      Schema.validate_tree(tree, mode)
    else
      {:ok, []}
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

  defp fetch_path(node, []), do: {:ok, node}
  defp fetch_path(%Tagged{value: value}, path), do: fetch_path(value, path)
  defp fetch_path(%Array{}, _path), do: not_a_container()

  defp fetch_path(map, [key | rest]) when is_map(map) and is_binary(key) do
    case Map.fetch(map, key) do
      {:ok, value} -> fetch_path(value, rest)
      :error -> missing_path(key)
    end
  end

  defp fetch_path(list, [index | rest]) when is_list(list) and is_integer(index) and index >= 0 do
    case Enum.fetch(list, index) do
      {:ok, value} -> fetch_path(value, rest)
      :error -> missing_path(index)
    end
  end

  defp fetch_path(_node, [step | _rest]), do: bad_step(step)

  defp not_a_container do
    Error.wrap(
      reason: :bad_path,
      message: "path continues into an ndarray; use ASDF.Array.slice/2"
    )
  end

  defp missing_path(step) do
    Error.wrap(reason: :bad_path, message: "path step #{inspect(step)} was not found")
  end

  defp bad_step(step) do
    Error.wrap(reason: :bad_path, message: "path step #{inspect(step)} does not match the node")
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
