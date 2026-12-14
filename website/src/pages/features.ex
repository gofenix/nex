defmodule NexWebsite.Pages.Features do
  use Nex
  alias NexWebsite.CodeExamples

  def mount(_req) do
    %{
      title: "Features — Nex and Phoenix LiveView",
      counter: elem(CodeExamples.get("index_page.md"), 0),
      form: elem(CodeExamples.get("live_form.md"), 0),
      stream: elem(CodeExamples.get("sse_stream.md"), 0)
    }
  end

  def render(assigns) do
    ~H"""
    <main class="home">
      <section class="wrap features-intro">
        <h1>How Nex works</h1>
        <p>Phoenix LiveView manages the connection, keeps state in an Elixir process and sends changes to the browser. Nex adds file-based routes, a page convention and a built-in client setup.</p>
      </section>
      <section class="home-section">
        <div class="wrap split">
          <div>
            <h2>A page in one file</h2>
            <p>Start with a map from <code>mount()</code>. The template reads its values with <code>@count</code>. The button names the function to call. Each click returns a map with the new count.</p>
            <p>Nex translates these functions into LiveView callbacks. For timer messages or PubSub subscriptions, use native callbacks such as <code>handle_info/2</code> and <code>mount/3</code>.</p>
            <a href="/examples/counter">Try the counter</a>
          </div>
          <div class="editor"><div class="filename">src/pages/index.ex</div><pre><code>{@counter}</code></pre></div>
        </div>
      </section>
      <section class="home-section">
        <div class="wrap split">
          <div>
            <h2>Forms with a live preview</h2>
            <p><code>phx-change</code> sends the current fields to <code>preview</code>. On submit, <code>add_todo</code> trims the title and updates the list.</p>
            <p>Each tab has its own process. Save data to a database when it needs to survive a new mount. Validate the submitted fields and check permissions on the server.</p>
            <a href="/docs/tutorial_03_forms">Read the forms guide</a>
          </div>
          <div class="editor"><div class="filename">src/pages/tasks.ex</div><pre><code>{@form}</code></pre></div>
        </div>
      </section>
      <section class="home-section">
        <div class="wrap split">
          <div>
            <h2>Ordinary HTTP routes</h2>
            <p>Use <code>use Nex</code> for a server-rendered page or JSON endpoint. API handlers receive a <code>Nex.Req</code>. Use HTTP forms for operations that set cookies, including login and logout.</p>
            <a href="/docs/adv_api_guide">Read the API guide</a>
          </div>
          <div>
            <h2>Working with AI tools</h2>
            <p>Keeping the template and its event handlers in one module lets a coding assistant see both sides of a change. Shared components and database access still need context from other files.</p>
            <p>Run <code>mix nex.check</code> for route checks and exercise events with a connected client. Route checks alone cannot prove that permissions or business rules are correct.</p>
          </div>
        </div>
      </section>
      <section class="home-section">
        <div class="wrap split">
          <div>
            <h2>Server-sent events</h2>
            <p>For clients that only need a stream of updates, an API route can send events over HTTP. This example sends one update and ends the response. A client can subscribe with <code>EventSource</code>.</p>
            <a href="/docs/ext_sse_guide">Explore streaming APIs</a>
          </div>
          <pre><code>{@stream}</code></pre>
        </div>
      </section>
      <section class="home-section"><div class="wrap cta"><h2>Build your first page</h2><a href="/getting_started" class="button">Get started</a></div></section>
    </main>
    """
  end
end
