defmodule NexWebsite.Pages.GettingStarted do
  use Nex

  def mount(_req) do
    {code, "elixir"} = NexWebsite.CodeExamples.get("hello_page.md")

    %{
      title: "Getting started with Nex",
      hello: String.replace(code, "MyApp.Pages.", "Counter.Pages.")
    }
  end

  def render(assigns) do
    ~H"""
    <div class="wrap">
      <article class="docs-prose docs-start">
        <h1>Build your first LiveView page</h1>
        <p>
          Run a counter, then add a page of your own. Use the source checkout for
          <code>Nex.Page</code>. The stable Hex packages have a
          <a href="/docs/getting_started">separate installation path</a>.
        </p>
        <ol class="docs-steps">
          <li>
            <h2>Get the example</h2>
            <p>Install Git and Elixir 1.18 or later with Mix. In a terminal, run</p>
            <pre><code>git clone https://github.com/gofenix/nex.git
    cd nex/examples/counter
    mix deps.get</code></pre>
            <p>The counter uses the local framework in this checkout. You can skip the generator.</p>
          </li>
          <li>
            <h2>Run the counter</h2>
            <pre><code>mix nex.dev</code></pre>
            <p>
              Open <a href="http://localhost:4000">localhost:4000</a>. Click <strong>+</strong>
              twice to reach 2. Reload to reset the count. Each tab has its own LiveView state.
            </p>
          </li>
          <li>
            <h2>Add a page</h2>
            <p>Leave the server running. Create <code>src/pages/hello.ex</code> in the counter project.</p>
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
