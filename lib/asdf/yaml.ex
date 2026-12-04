defmodule ASDF.YAML do
  @moduledoc """
  One YAML 1.1 document, with tags kept as strings.

  Tokens come from `yamerl_parser`. This module builds the tree itself so an
  unrecognized tag cannot select a constructor module, and so file text is
  never turned into an atom. Aliases share the anchored term. A wide alias
  list still counts against `max_aliases`.

  Mapping keys must be booleans, integers, or strings. That is the ASDF YAML
  subset. Merge keys (`<<`) are ordinary keys: this parser does not expand them.
  The subset chapter we could retrieve does not require expansion.
  """

  alias ASDF.Error
  alias ASDF.Limits
  alias ASDF.Tagged
  alias ASDF.Warning
  alias ASDF.YAML.Scalar

  defstruct stack: [:root],
            anchors: %{},
            pending_anchor: nil,
            aliases: 0,
            nodes: 0,
            warnings: [],
            mode: :strict,
            limits: nil,
            docs: 0

  @typedoc """
  Parser state while one document is being built. `parse/2` does not return
  this struct.

    * `:stack` — open collections, outermost last
    * `:anchors` — anchor name to the anchored term
    * `:pending_anchor` — anchor waiting for its node, or `nil`
    * `:aliases` — alias nodes seen so far
    * `:nodes` — nodes seen so far
    * `:warnings` — permissive-mode recoveries
    * `:mode` — `:strict` or `:permissive`
    * `:limits` — the `%ASDF.Limits{}` for this parse
    * `:docs` — documents started; ASDF allows one
  """
  @type t :: %__MODULE__{
          stack: list(),
          anchors: %{optional(String.t()) => term()},
          pending_anchor: String.t() | nil,
          aliases: non_neg_integer(),
          nodes: non_neg_integer(),
          warnings: [Warning.t()],
          mode: mode(),
          limits: Limits.t() | nil,
          docs: non_neg_integer()
        }

  @typedoc """
  How duplicate mapping keys are handled.

  `:strict` returns `reason: :duplicate_key`. `:permissive` keeps the last
  value and adds an `%ASDF.Warning{}`.
  """
  @type mode :: :strict | :permissive

  @doc """
  Parses one ASDF tree document.

  `binary` is the tree only, from `%YAML` or `---` through the closing `...`
  line. `opts` accepts:

    * `:limits` — an `%ASDF.Limits{}` or a keyword list of its fields
    * `:mode` — `:strict` (default) or `:permissive`

  Returns `{:ok, value, warnings}`. Tags stay `%ASDF.Tagged{}`. Mapping keys
  are booleans, integers, or strings. An empty `%YAML 1.1` document returns
  `{:ok, "", []}`.

  Returns `{:error, %ASDF.Error{}}` and does not raise. Reasons include
  `:unsupported_yaml_version` when the directive is missing or is not 1.1,
  `:yaml_syntax` for a token the parser rejects, `:duplicate_key` in strict
  mode, `:multiple_documents`, `:unsupported_float` for `.inf` and `.nan`,
  and the limit reasons from `ASDF.Limits`.

  ## Examples

      iex> {:ok, value, []} = ASDF.YAML.parse("%YAML 1.1\\n---\\nhello: world\\n...\\n", [])
      ...> value
      %{"hello" => "world"}

      iex> {:error, error} = ASDF.YAML.parse("---\\nhello: world\\n...\\n", [])
      ...> error.reason
      :unsupported_yaml_version

      iex> {:error, error} = ASDF.YAML.parse("%YAML 1.1\\n---\\nvalue: .inf\\n...\\n", [])
      ...> error.reason
      :unsupported_float
  """
  @spec parse(binary(), keyword()) :: {:ok, term(), [Warning.t()]} | {:error, Error.t()}
  def parse(binary, opts) when is_binary(binary) and is_list(opts) do
    with {:ok, limits} <- fetch_limits(opts),
         {:ok, mode} <- fetch_mode(opts),
         :ok <- reject_bom(binary),
         {:ok, tokens} <- tokenize(binary) do
      state = %__MODULE__{limits: limits, mode: mode}
      consume(tokens, state)
    end
  end

  defp fetch_limits(opts) do
    case Keyword.get(opts, :limits) do
      nil -> {:ok, Limits.default()}
      %Limits{} = limits -> {:ok, limits}
      other when is_list(other) -> Limits.new(other)
    end
  end

  defp fetch_mode(opts) do
    case Keyword.get(opts, :mode, :strict) do
      :strict ->
        {:ok, :strict}

      :permissive ->
        {:ok, :permissive}

      other ->
        Error.wrap(
          reason: :bad_mode,
          message: "mode must be :strict or :permissive, got #{inspect(other)}"
        )
    end
  end

  defp reject_bom(<<0xEF, 0xBB, 0xBF, _::binary>>) do
    Error.wrap(
      reason: :invalid_encoding,
      offset: 0,
      message: "ASDF trees must not start with a UTF-8 BOM"
    )
  end

  defp reject_bom(_binary), do: :ok

  defp tokenize(binary) do
    Application.ensure_all_started(:yamerl)
    {:ok, agent} = Agent.start_link(fn -> [] end)

    fun = fn token ->
      Agent.update(agent, &[token | &1])
      :ok
    end

    try do
      :yamerl_parser.string(binary, [{:token_fun, fun}])
      {:ok, Agent.get(agent, &Enum.reverse/1)}
    catch
      :throw, thrown ->
        yaml_throw(thrown)

      kind, reason ->
        Error.wrap(
          reason: :yaml_syntax,
          message: "YAML parser failed: #{inspect({kind, reason}, limit: 4)}"
        )
    after
      Agent.stop(agent)
    end
  end

  defp yaml_throw({:yamerl_exception, errors}), do: yaml_errors(errors)
  defp yaml_throw(errors) when is_list(errors), do: yaml_errors(errors)

  defp yaml_throw(other) do
    Error.wrap(reason: :yaml_syntax, message: "YAML parser failed: #{inspect(other, limit: 5)}")
  end

  defp yaml_errors([{:yamerl_parsing_error, _type, text, line, column, name, _, _} | _]) do
    Error.wrap(
      reason: syntax_reason(name),
      line: line,
      column: column,
      message: "YAML syntax error: #{chars_to_string(text)}"
    )
  end

  defp yaml_errors(_errors) do
    Error.wrap(reason: :yaml_syntax, message: "YAML syntax error")
  end

  defp syntax_reason(name) when is_atom(name), do: name
  defp syntax_reason(_name), do: :yaml_syntax

  defp consume([], state), do: finish(state)

  defp consume([token | rest], state) do
    case step(token, state) do
      {:ok, state} -> consume(rest, state)
      {:error, %Error{}} = error -> error
    end
  end

  defp step({:yamerl_stream_start, _, _, _}, state), do: {:ok, state}
  defp step({:yamerl_stream_end, _, _}, state), do: {:ok, state}
  defp step({:yamerl_tag_directive, _, _, _, _}, state), do: {:ok, state}
  defp step({:yamerl_reserved_directive, _, _, _, _, _}, state), do: {:ok, state}

  defp step({:yamerl_yaml_directive, line, _col, version}, state) do
    if version == {1, 1} do
      {:ok, state}
    else
      Error.wrap(
        reason: :unsupported_yaml_version,
        line: line,
        message: "ASDF trees require %YAML 1.1, got #{format_version(version)}"
      )
    end
  end

  defp step({:yamerl_doc_start, line, _col, version, _tags}, state) do
    cond do
      state.docs > 0 ->
        Error.wrap(
          reason: :multiple_documents,
          line: line,
          message: "ASDF tree must contain exactly one YAML document"
        )

      version != {1, 1} ->
        Error.wrap(
          reason: :unsupported_yaml_version,
          line: line,
          message:
            "ASDF trees require an explicit %YAML 1.1 directive, got #{format_version(version)}"
        )

      true ->
        {:ok, %{state | docs: 1}}
    end
  end

  defp step({:yamerl_doc_end, line, _col}, state) do
    case state.stack do
      [:root] ->
        {:ok, state}

      [{:root, _value}] ->
        {:ok, state}

      _ ->
        Error.wrap(
          reason: :truncated_tree,
          line: line,
          message: "YAML document ended inside a collection"
        )
    end
  end

  defp step({:yamerl_mapping_key, _, _}, state), do: {:ok, state}
  defp step({:yamerl_mapping_value, _, _}, state), do: {:ok, state}
  defp step({:yamerl_sequence_entry, _, _}, state), do: {:ok, state}

  defp step({:yamerl_anchor, line, col, name}, state) do
    with {:ok, name} <- chars_to_binary(name, line) do
      place_anchor(state, name, col, line)
    end
  end

  defp step({:yamerl_alias, line, _col, name}, state) do
    with {:ok, name} <- chars_to_binary(name, line),
         {:ok, state} <- count_alias(state, line),
         {:ok, state} <- count_node(state, line),
         {:ok, value} <- fetch_anchor(state, name, line),
         {:ok, state} <- take_pending(state, line) do
      push_value(state, value, line)
    end
  end

  defp step({:yamerl_scalar, line, _col, tag, _style, _substyle, text}, state) do
    with {:ok, text} <- scalar_text(text, line, state.limits),
         {:ok, state} <- count_node(state, line),
         {:ok, value} <- scalar_value(tag_kind(tag), text, line),
         {:ok, state} <- bind_pending(state, line) do
      push_value(state, value, line)
    end
  end

  defp step({:yamerl_collection_start, line, col, tag, _style, kind}, state) do
    with :ok <- reject_collection_key(state, line),
         {:ok, state} <- count_node(state, line),
         :ok <- check_depth(state, line) do
      meta = %{tag: tag_kind(tag), line: line, col: col, anchor: state.pending_anchor}
      frame = open_frame(kind, meta)
      {:ok, %{state | stack: [frame | state.stack], pending_anchor: nil}}
    end
  end

  defp step({:yamerl_collection_end, line, _col, _style, kind}, state) do
    close_collection(state, kind, line)
  end

  defp step(token, _state) do
    Error.wrap(
      reason: :yaml_structure,
      message: "unsupported YAML token #{inspect(elem(token, 0))}"
    )
  end

  defp open_frame(:mapping, meta), do: {:map, meta, [], :key}
  defp open_frame(:sequence, meta), do: {:seq, meta, []}

  defp place_anchor(state, name, col, line) do
    case state.stack do
      [{:map, %{col: frame_col} = meta, pairs, phase} | rest] when col < frame_col ->
        put_frame_anchor(state, {:map, meta, pairs, phase}, rest, name, line)

      [{:seq, %{col: frame_col} = meta, items} | rest] when col < frame_col ->
        put_frame_anchor(state, {:seq, meta, items}, rest, name, line)

      _ ->
        set_pending(state, name, line)
    end
  end

  defp put_frame_anchor(_state, {_kind, %{anchor: existing}, _, _}, _rest, _name, line)
       when not is_nil(existing) do
    Error.wrap(
      reason: :yaml_structure,
      line: line,
      message: "two YAML anchors apply to the same collection"
    )
  end

  defp put_frame_anchor(_state, {_kind, %{anchor: existing}, _}, _rest, _name, line)
       when not is_nil(existing) do
    Error.wrap(
      reason: :yaml_structure,
      line: line,
      message: "two YAML anchors apply to the same collection"
    )
  end

  defp put_frame_anchor(state, {:map, meta, pairs, phase}, rest, name, _line) do
    {:ok, %{state | stack: [{:map, %{meta | anchor: name}, pairs, phase} | rest]}}
  end

  defp put_frame_anchor(state, {:seq, meta, items}, rest, name, _line) do
    {:ok, %{state | stack: [{:seq, %{meta | anchor: name}, items} | rest]}}
  end

  defp set_pending(%{pending_anchor: nil} = state, name, _line) do
    {:ok, %{state | pending_anchor: name}}
  end

  defp set_pending(_state, _name, line) do
    Error.wrap(
      reason: :yaml_structure,
      line: line,
      message: "two YAML anchors apply to the same node"
    )
  end

  defp reject_collection_key(%{stack: [{:map, _meta, _pairs, :key} | _]}, line) do
    Error.wrap(
      reason: :invalid_key,
      line: line,
      message: "ASDF mapping keys must be booleans, integers, or strings"
    )
  end

  defp reject_collection_key(_state, _line), do: :ok

  defp check_depth(state, line) do
    depth = Enum.count(state.stack, &collection_frame?/1)

    if depth >= state.limits.max_depth do
      Error.wrap(
        reason: :max_depth,
        line: line,
        message: "YAML nesting exceeds #{state.limits.max_depth}"
      )
    else
      :ok
    end
  end

  defp collection_frame?({:map, _, _, _}), do: true
  defp collection_frame?({:seq, _, _}), do: true
  defp collection_frame?(_frame), do: false

  defp close_collection(state, kind, line) do
    state = fill_missing_value(state)

    case state.stack do
      [{:seq, meta, items} | rest] when kind == :sequence ->
        finish_node(%{state | stack: rest}, meta, Enum.reverse(items), line)

      [{:map, meta, pairs, :key} | rest] when kind == :mapping ->
        finish_map(%{state | stack: rest}, meta, Enum.reverse(pairs), line)

      _ ->
        Error.wrap(
          reason: :yaml_structure,
          line: line,
          message: "YAML collection ended in an unexpected state"
        )
    end
  end

  defp fill_missing_value(%{stack: [{:map, meta, pairs, {:value, key}} | rest]} = state) do
    %{state | stack: [{:map, meta, [{key, nil} | pairs], :key} | rest]}
  end

  defp fill_missing_value(state), do: state

  defp finish_map(state, meta, pairs, line) do
    case accumulate_pairs(pairs, state.mode, %{}) do
      {:ok, map, extra} ->
        state = %{state | warnings: extra ++ state.warnings}
        finish_node(state, meta, map, line)

      {:error, %Error{}} = error ->
        error
    end
  end

  defp accumulate_pairs([], _mode, map), do: {:ok, map, []}

  defp accumulate_pairs([{key, value} | rest], mode, map) do
    if Map.has_key?(map, key) do
      duplicate_key(mode, key, value, map, rest)
    else
      accumulate_pairs(rest, mode, Map.put(map, key, value))
    end
  end

  defp duplicate_key(:strict, key, _value, _map, _rest) do
    Error.wrap(reason: :duplicate_key, message: "duplicate mapping key #{inspect(key)}")
  end

  defp duplicate_key(:permissive, key, value, map, rest) do
    case accumulate_pairs(rest, :permissive, Map.put(map, key, value)) do
      {:ok, map, warnings} ->
        warning = %Warning{
          reason: :duplicate_key,
          message: "duplicate mapping key #{inspect(key)}; kept the last value"
        }

        {:ok, map, [warning | warnings]}

      other ->
        other
    end
  end

  defp finish_node(state, meta, value, line) do
    with {:ok, value} <- wrap_tag(meta.tag, value, line),
         {:ok, state} <- register_anchor(state, meta.anchor, value, line) do
      push_value(state, value, line)
    end
  end

  defp scalar_value(:plain, text, line) do
    case Scalar.resolve_plain(text) do
      {:unsupported_float, kind} -> unsupported_float(line, kind)
      value -> {:ok, value}
    end
  end

  defp scalar_value(:string, text, _line), do: {:ok, text}

  defp scalar_value(tag, text, line) do
    wrap_tag(tag, text, line)
  end

  defp wrap_tag(:plain, value, _line), do: {:ok, value}
  defp wrap_tag(:string, value, _line) when is_binary(value), do: {:ok, value}

  defp wrap_tag({:tag, "tag:yaml.org,2002:str"}, value, line) do
    if is_binary(value) do
      {:ok, value}
    else
      type_error(line, "string")
    end
  end

  defp wrap_tag({:tag, "tag:yaml.org,2002:null"}, _value, _line), do: {:ok, nil}

  defp wrap_tag({:tag, "tag:yaml.org,2002:bool"}, value, line) when is_binary(value) do
    case Scalar.parse_bool(value) do
      {:ok, bool} -> {:ok, bool}
      :error -> type_error(line, "bool")
    end
  end

  defp wrap_tag({:tag, "tag:yaml.org,2002:int"}, value, line) when is_binary(value) do
    case Scalar.parse_int(value) do
      {:ok, int} -> {:ok, int}
      :error -> type_error(line, "int")
    end
  end

  defp wrap_tag({:tag, "tag:yaml.org,2002:float"}, value, line) when is_binary(value) do
    case Scalar.parse_float_text(value) do
      {:ok, float} -> {:ok, float}
      {:unsupported_float, kind} -> unsupported_float(line, kind)
      :error -> type_error(line, "float")
    end
  end

  defp wrap_tag({:tag, "tag:yaml.org,2002:binary"}, value, line) when is_binary(value) do
    case Base.decode64(value, ignore: :whitespace) do
      {:ok, decoded} -> {:ok, decoded}
      :error -> type_error(line, "binary")
    end
  end

  defp wrap_tag({:tag, uri}, value, _line) do
    {:ok, %Tagged{tag: uri, value: value}}
  end

  defp wrap_tag(_tag, _value, line), do: type_error(line, "scalar")

  defp type_error(line, expected) do
    Error.wrap(reason: :invalid_scalar, line: line, message: "YAML node is not a #{expected}")
  end

  defp unsupported_float(line, kind) do
    Error.wrap(
      reason: :unsupported_float,
      line: line,
      message: "YAML #{kind} is not representable on this runtime"
    )
  end

  defp bind_pending(state, _line) do
    case state.pending_anchor do
      nil ->
        {:ok, state}

      name ->
        # Registration happens in push_value/3, once the scalar exists.
        {:ok, %{state | pending_anchor: {:ready, name}}}
    end
  end

  defp push_value(state, value, line) do
    {state, anchor} = pop_ready_anchor(state)

    with {:ok, state} <- register_anchor(state, anchor, value, line) do
      insert_value(state, value, line)
    end
  end

  defp pop_ready_anchor(%{pending_anchor: {:ready, name}} = state) do
    {%{state | pending_anchor: nil}, name}
  end

  defp pop_ready_anchor(state), do: {state, nil}

  defp insert_value(%{stack: [:root]} = state, value, _line) do
    {:ok, %{state | stack: [{:root, value}]}}
  end

  defp insert_value(%{stack: [{:root, _}]}, _value, line) do
    Error.wrap(
      reason: :multiple_documents,
      line: line,
      message: "ASDF tree must contain exactly one root node"
    )
  end

  defp insert_value(%{stack: [{:seq, meta, items} | rest]} = state, value, _line) do
    {:ok, %{state | stack: [{:seq, meta, [value | items]} | rest]}}
  end

  defp insert_value(%{stack: [{:map, meta, pairs, :key} | rest]} = state, value, line) do
    if key_allowed?(value) do
      {:ok, %{state | stack: [{:map, meta, pairs, {:value, value}} | rest]}}
    else
      Error.wrap(
        reason: :invalid_key,
        line: line,
        message: "ASDF mapping keys must be booleans, integers, or strings"
      )
    end
  end

  defp insert_value(%{stack: [{:map, meta, pairs, {:value, key}} | rest]} = state, value, _line) do
    {:ok, %{state | stack: [{:map, meta, [{key, value} | pairs], :key} | rest]}}
  end

  defp insert_value(_state, _value, line) do
    Error.wrap(
      reason: :yaml_structure,
      line: line,
      message: "YAML node appeared outside a document"
    )
  end

  defp key_allowed?(value) when is_binary(value) or is_integer(value) or is_boolean(value),
    do: true

  defp key_allowed?(_value), do: false

  defp register_anchor(state, nil, _value, _line), do: {:ok, state}

  defp register_anchor(state, name, value, line) do
    if Map.has_key?(state.anchors, name) do
      Error.wrap(
        reason: :duplicate_anchor,
        line: line,
        message: "duplicate YAML anchor #{inspect(name)}"
      )
    else
      {:ok, %{state | anchors: Map.put(state.anchors, name, value)}}
    end
  end

  defp fetch_anchor(state, name, line) do
    case Map.fetch(state.anchors, name) do
      {:ok, value} ->
        {:ok, value}

      :error ->
        Error.wrap(
          reason: :unknown_anchor,
          line: line,
          message: "YAML alias *#{name} has no anchor"
        )
    end
  end

  defp count_node(state, line) do
    nodes = state.nodes + 1

    if nodes > state.limits.max_nodes do
      Error.wrap(
        reason: :too_many_nodes,
        line: line,
        message: "YAML document exceeds #{state.limits.max_nodes} nodes"
      )
    else
      {:ok, %{state | nodes: nodes}}
    end
  end

  defp count_alias(state, line) do
    aliases = state.aliases + 1

    if aliases > state.limits.max_aliases do
      Error.wrap(
        reason: :too_many_aliases,
        line: line,
        message: "YAML document exceeds #{state.limits.max_aliases} aliases"
      )
    else
      {:ok, %{state | aliases: aliases}}
    end
  end

  defp take_pending(%{pending_anchor: nil} = state, _line), do: {:ok, state}

  defp take_pending(_state, line) do
    Error.wrap(reason: :yaml_structure, line: line, message: "a YAML anchor cannot name an alias")
  end

  defp scalar_text(chars, line, limits) do
    with {:ok, text} <- chars_to_binary(chars, line) do
      if byte_size(text) > limits.max_scalar_bytes do
        Error.wrap(
          reason: :scalar_too_large,
          line: line,
          message: "YAML scalar exceeds #{limits.max_scalar_bytes} bytes"
        )
      else
        {:ok, text}
      end
    end
  end

  defp tag_kind({:yamerl_tag, _, _, {:non_specific, ~c"?"}}), do: :plain
  defp tag_kind({:yamerl_tag, _, _, {:non_specific, ~c"!"}}), do: :string

  defp tag_kind({:yamerl_tag, _, _, uri}) when is_list(uri) do
    {:tag, chars_to_string(uri)}
  end

  defp chars_to_binary(chars, line) do
    case :unicode.characters_to_binary(chars) do
      binary when is_binary(binary) ->
        {:ok, binary}

      _ ->
        Error.wrap(
          reason: :invalid_encoding,
          line: line,
          message: "YAML text is not valid Unicode"
        )
    end
  end

  defp chars_to_string(chars) do
    case :unicode.characters_to_binary(chars) do
      binary when is_binary(binary) -> binary
      _ -> ""
    end
  end

  defp finish(%{docs: 0}) do
    Error.wrap(reason: :empty_tree, message: "ASDF tree does not contain a YAML document")
  end

  defp finish(%{stack: [{:root, value}], warnings: warnings}) do
    {:ok, value, Enum.reverse(warnings)}
  end

  defp finish(%{stack: [:root], warnings: warnings, docs: 1}) do
    {:ok, nil, Enum.reverse(warnings)}
  end

  defp finish(_state) do
    Error.wrap(reason: :truncated_tree, message: "YAML document ended inside a collection")
  end

  defp format_version({major, minor}), do: "#{major}.#{minor}"
  defp format_version(other), do: inspect(other)
end
