defmodule NexWebsite.Pages.Index do
  use Nex.Page
  alias NexWebsite.CodeExamples
  alias NexWebsite.Components.HomeExamples

  def mount() do
    %{
      title: "Nex — Build interactive web apps in pure Elixir",
      count: 0,
      example: elem(CodeExamples.get("index_page.md"), 0),
      routes: elem(CodeExamples.get("file_routing.md"), 0),
      form:
        ~S"""
        <form phx-submit="add">
          <input name="title" />
          <button>Add</button>
        </form>
        """
        |> String.trim(),
      api:
        ~S"""
        defmodule MyApp.Api.Users.Id do
          use Nex

          def get(req) do
            Nex.json(%{id: req.query["id"]})
          end
        end
        """
        |> String.trim()
    }
  end

  def render() do
    ~H"""
    <main class="home">
      <section class="hero wrap">
        <div>
          <h1>Build interactive web apps in pure Elixir.</h1>
          <p>File-based routing. LiveView interactivity. No JavaScript to write.</p>
          <div class="actions">
            <a class="button" href="/getting_started">Get started</a>
            <a class="button secondary" href="#examples">Explore examples</a>
          </div>
        </div>
        <div class="editor">
          <div class="filename">src/pages/index.ex</div>
          <pre><code>{@example}</code></pre>
          <div class="preview">
            <button class="button" phx-click="increment" aria-live="polite">Count: {@count}</button>
            <span class="connected">Connected</span>
          </div>
        </div>
      </section>

      <section class="home-section">
        <div class="wrap split">
          <div>
            <h2>Routes follow files</h2>
            <p>Create a file in <code>src/pages</code> for a page or <code>src/api</code> for an endpoint. Brackets mark a dynamic segment like a post ID.</p>
            <a href="/docs/tutorial_05_routing">Learn file routing</a>
          </div>
          <pre><code>{@routes}</code></pre>
        </div>
      </section>
      <section class="home-section">
        <div class="wrap split">
          <div>
            <h2>Keep state on the page</h2>
            <p>A form sends its fields to an Elixir function. Return the changed values and LiveView updates the browser over a WebSocket.</p>
            <a href="/docs/tutorial_03_forms">Handle form events</a>
          </div>
          <div class="editor">
            <pre><code>{@form}</code></pre>
            <pre><code>def add(%&#123;"title" =&gt; title&#125;, state) do
      %&#123;todos: [title | state.todos]&#125;
    end</code></pre>
          </div>
        </div>
      </section>
      <section class="home-section">
        <div class="wrap split">
          <div>
            <h2>Serve a JSON API</h2>
            <p>Read path and query parameters from <code>req.query</code> and submitted data from <code>req.body</code>. Add NexBase when your app needs SQLite or PostgreSQL.</p>
            <a href="/docs/adv_api_guide">Build an API</a>
          </div>
          <div class="editor">
            <div class="filename">src/api/users/[id].ex</div>
            <pre><code>{@api}</code></pre>
          </div>
        </div>
      </section>
      <HomeExamples.render />
      <section class="home-section">
        <div class="wrap split">
          <div>
            <h2>Deploy an OTP release</h2>
            <p>In a generated project, check the routes, build a production manifest and package the app with its runtime.</p>
            <a href="/docs/tutorial_06_deployment">Deployment guide</a>
          </div>
          <pre><code>mix nex.check
    MIX_ENV=prod mix nex.build
    MIX_ENV=prod mix release</code></pre>
        </div>
      </section>
      <section class="home-section">
        <div class="wrap cta"><h2>Build your first page</h2><a class="button" href="/getting_started">Get started</a></div>
      </section>
    </main>
    """
  end

  def increment(state), do: %{count: state.count + 1}
end
