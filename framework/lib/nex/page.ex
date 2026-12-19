defmodule Nex.Page do
  @moduledoc """
  A Phoenix LiveView with map-based initialization and event handlers.

      defmodule Counter.Pages.Index do
        use Nex.Page

        def mount(), do: %{count: 0}

        def render() do
          ~H"<button phx-click='increment'>{@count}</button>"
        end

        def increment(state), do: %{count: state.count + 1}
      end

  `mount/1` receives a GET `Nex.Req` with only the original request path and
  query (including route parameters). The signed URL data is client-visible.
  Mount normally runs twice, once for HTTP and again for the live connection.
  Reconnecting can repeat it. Keep writes in events and use an HTTP endpoint
  for cookie changes, including login and logout.

  Nex mounts LiveViews outside Phoenix.Router, so router-dependent callbacks
  and navigation such as `handle_params/3` and `push_patch/2` are unavailable.
  Use standard links or HTTP redirects to change pages.

  LiveView logging defaults to `false` to avoid logging private session values.
  Explicitly enabling it can expose credentials in logs.

  A handler accepts `state` or `params, state`, returning a
  map of changed assigns. LiveView owns `:__changed__`, so patches cannot set it.
  Validate event parameters and authorize each operation.

  Literal events in the page's render template are registered at compile time.
  Use `events [:save, :remove]` for bindings in other modules or dynamic names.
  Native `mount/3`, `render/1`, and `handle_event/3` callbacks are supported.
  Defining a native event callback takes over all event dispatch for that page.
  """

  alias Phoenix.LiveView.Tokenizer

  @bindings ~w(phx-click phx-click-away phx-submit phx-change phx-keydown phx-keyup
               phx-window-keydown phx-window-keyup phx-focus phx-blur phx-window-focus
               phx-window-blur phx-viewport-top phx-viewport-bottom)
  @reserved ~w(mount render handle_event handle_params handle_info handle_call handle_cast
               handle_async terminate code_change format_status on_mount layout head paths
               render_mode module_info behaviour_info)a

  defmacro __using__(opts) do
    quote do
      use Phoenix.LiveView, unquote(Keyword.put_new(opts, :log, false))
      on_mount(Nex.Page)
      import Phoenix.Component.Declarative, except: [def: 2]
      import Nex.Page, only: [def: 2, events: 1]
      import Phoenix.HTML, only: [raw: 1]
      import Nex.Helpers, except: [link: 1]
      alias Nex.Session
      alias Nex.Cookie
      alias Nex.Flash

      Module.register_attribute(__MODULE__, :nex_events, accumulate: true)
      @on_definition Nex.Page
      @before_compile Nex.Page
    end
  end

  @doc false
  def on_mount(:default, _params, session, socket) do
    if Phoenix.LiveView.connected?(socket), do: Nex.Live.restore_session(session)
    {:cont, socket}
  end

  @doc false
  defmacro def({:render, meta, []}, body) do
    quote line: meta[:line] do
      Phoenix.Component.Declarative.def(render(var!(assigns)), unquote(body))
    end
  end

  defmacro def(head, body) do
    quote do
      Phoenix.Component.Declarative.def(unquote(head), unquote(body))
    end
  end

  @doc "Registers named page events referenced outside the page's literal HEEx."
  defmacro events(names) when is_list(names) do
    unless Enum.all?(names, &is_atom/1),
      do: raise(ArgumentError, "events expects a list of atoms")

    quote do
      @nex_events unquote(Enum.map(names, &Atom.to_string/1))
    end
  end

  @doc false
  def __on_definition__(env, :def, :render, [_], _, body) do
    Macro.prewalk(body, fn
      {:sigil_H, _, [{:<<>>, _, [source]}, _]} = ast when is_binary(source) ->
        Module.put_attribute(env.module, :nex_events, literal_events(source))
        ast

      ast ->
        ast
    end)
  end

  def __on_definition__(_, _, _, _, _, _), do: :ok

  @doc false
  def literal_events(source) do
    {:ok, nodes} = EEx.tokenize(source)
    tokenizer = Tokenizer.init(0, "nofile", source, Phoenix.LiveView.HTMLEngine)

    {tokens, _} =
      Enum.reduce(nodes, {[], {:text, :enabled}}, fn
        {:text, text, meta}, {acc, cont} ->
          Tokenizer.tokenize(List.to_string(text), Map.to_list(meta), acc, cont, tokenizer)

        _, acc ->
          acc
      end)

    for attrs <- event_attributes(Enum.reverse(tokens), nil),
        not List.keymember?(attrs, "phx-target", 0),
        {name, value, _} <- attrs,
        name in @bindings,
        event = literal(value),
        is_binary(event),
        uniq: true,
        do: event
  end

  # HEEx tokenizes markup inside textarea and title as tags. Browsers treat it as text.
  defp event_attributes([], _), do: []

  defp event_attributes([{:close, :tag, name, _} | rest], name),
    do: event_attributes(rest, nil)

  defp event_attributes([{kind, name, attrs, meta} | rest], nil)
       when kind in [:tag, :local_component, :remote_component] do
    skip =
      if kind == :tag and meta[:closing] != :self and
           String.downcase(name, :ascii) in ~w(textarea title script style),
         do: name

    attrs =
      for {key, value, location} <- attrs,
          is_binary(key),
          do: {String.downcase(key, :ascii), value, location}

    [attrs | event_attributes(rest, skip)]
  end

  defp event_attributes([_ | rest], skip), do: event_attributes(rest, skip)

  defp literal({:string, event, _}), do: event

  defp literal({:expr, source, _}) do
    case Code.string_to_quoted(source) do
      {:ok, text} when is_binary(text) -> text
      _ -> nil
    end
  end

  defp literal(_), do: nil

  defmacro __before_compile__(env) do
    names =
      Module.get_attribute(env.module, :nex_events)
      |> List.flatten()
      |> Enum.uniq()
      |> Enum.sort()

    native? = Module.defines?(env.module, {:handle_event, 3})
    handlers = unless native?, do: handlers!(env, names), else: []

    quote do
      unquote(mount_callback(env))
      @doc false
      def __nex_events__(), do: unquote(Keyword.keys(handlers))
      unquote_splicing(Enum.map(handlers, &handler/1))

      unquote(
        unless native? do
          quote do
            def handle_event(_name, _params, socket), do: {:noreply, socket}
          end
        end
      )
    end
  end

  defp handlers!(env, names) do
    functions = Module.definitions_in(env.module, :def)

    Enum.map(names, fn name ->
      matches =
        for {fun, arity} <- functions,
            arity in [1, 2],
            fun not in @reserved,
            not String.starts_with?(name, "__"),
            Atom.to_string(fun) == name,
            do: {fun, arity}

      case matches do
        [match] ->
          match

        _ ->
          raise CompileError,
            file: env.file,
            line: env.line,
            description:
              "expected exactly one public event handler #{name}(state) or #{name}(params, state)"
      end
    end)
  end

  defp mount_callback(env) do
    case for(arity <- [0, 1, 3], Module.defines?(env.module, {:mount, arity}), do: arity) do
      [] ->
        nil

      [3] ->
        nil

      [0] ->
        quote do
          def mount(_params, _session, socket), do: {:ok, Nex.Page.patch(socket, mount())}
        end

      [1] ->
        quote do
          def mount(_params, session, socket) do
            {:ok, Nex.Page.patch(socket, mount(Nex.Page.request(session)))}
          end
        end

      _ ->
        raise CompileError,
          file: env.file,
          line: env.line,
          description: "choose one of mount/0, mount/1, or native mount/3"
    end
  end

  defp handler({fun, arity}) do
    params = if arity == 2, do: quote(do: params), else: quote(do: _params)
    args = if arity == 2, do: [params, quote(do: state)], else: [quote(do: state)]

    quote do
      def handle_event(unquote(Atom.to_string(fun)), unquote(params), socket) do
        state = Map.drop(socket.assigns, [:__changed__, :flash, :live_action, :streams])
        {:noreply, Nex.Page.patch(socket, unquote(fun)(unquote_splicing(args)))}
      end
    end
  end

  @doc false
  def request(session) do
    %Nex.Req{
      path: Map.get(session, "nex_path", "/"),
      query: Map.get(session, "nex_query", %{}),
      method: "GET",
      headers: %{},
      cookies: %{},
      private: %{}
    }
  end

  @doc false
  def patch(_, %{__changed__: _}) do
    raise %ArgumentError{
      message: ":__changed__ is managed by LiveView and cannot be set by a page patch"
    }
  end

  def patch(socket, map) when is_map(map) and not is_struct(map) do
    Phoenix.Component.assign(socket, map)
  end

  def patch(_, _), do: raise(ArgumentError, "Nex.Page callbacks must return a plain map")
end
