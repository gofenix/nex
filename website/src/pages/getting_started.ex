defmodule NexWebsite.Pages.GettingStarted do
  use Nex

  def mount(_req) do
    {code, "elixir"} = NexWebsite.CodeExamples.get("hello_page.md")

    %{
      title: "Getting started with Nex",
      hello: code
    }
  end

  def render(assigns) do
    ~H"""
    <div class="wrap">
      <article class="docs-prose docs-start">
        <h1>Build your first LiveView page</h1>
        <p>
          Create an Elixir app, try its counter and add your own page.
          See <a href="/docs/getting_started">installation</a> for prerequisites,
          dependency updates and the SaaS starter.
        </p>
        <ol class="docs-steps">
          <li>
            <h2>Create a project</h2>
            <p>Install Git and Elixir 1.18 or later. On a fresh Mix installation, run
              <code>mix local.hex</code> and <code>mix local.rebar</code> first.</p>
            <pre><code>mix archive.install git https://github.com/gofenix/nex.git branch main --sparse installer
    mix nex.new my_app
    cd my_app</code></pre>
            <p>Nex comes from Git and third-party dependencies come from Hex.
              Commit <code>mix.lock</code> to pin the revisions.</p>
          </li>
          <li>
            <h2>Run the counter</h2>
            <pre><code>mix nex.dev</code></pre>
            <p>
              Open <a href="http://localhost:4000">localhost:4000</a>. Click <strong>Increment</strong>
              twice to reach 2. Click <strong>Reset</strong> to return to 0. Each tab has its own LiveView state.
            </p>
          </li>
          <li>
            <h2>Add a page</h2>
            <p>Leave the server running. Create <code>src/pages/hello.ex</code> in <code>my_app</code>.</p>
            <pre><code>{@hello}</code></pre>
            <p>
              Visit <a href="http://localhost:4000/hello">localhost:4000/hello</a>.
              The button calls <code>increment</code> and LiveView updates the count.
              Try changing the starting value in <code>mount()</code>.
            </p>
          </li>
        </ol>
        <a class="button" href="/docs/tutorial_03_forms">Build a form →</a>
        <a class="button secondary" href="/#examples">Browse examples</a>
      </article>
    </div>
    """
  end
end
