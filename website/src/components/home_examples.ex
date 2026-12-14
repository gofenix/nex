defmodule NexWebsite.Components.HomeExamples do
  use Nex
  alias NexWebsite.ExamplesCatalog

  def render(assigns) do
    ~H"""
    <section class="home-section" id="examples">
      <div class="wrap">
        <h2>Learn Nex by building</h2>
        <ol class="lessons">
          <li :for={{example, number} <- Enum.with_index(ExamplesCatalog.all(), 1)}>
            <span aria-hidden="true">{String.pad_leading(to_string(number), 2, "0")}</span>
            <div><h3>{example.title}</h3><p>{example.summary}</p></div>
            <div class="actions">
              <a class="button secondary" href={"/examples/" <> example.slug} aria-label={"Try demo: " <> example.title}>Try demo</a>
              <a href={ExamplesCatalog.github_url(example.slug)} aria-label={"Source for " <> example.title}>View source</a>
            </div>
          </li>
        </ol>
        <p>For a larger application, explore the <a href="https://github.com/gofenix/nex/tree/main/showcase/bestof_ex">Best of Elixir showcase</a>.</p>
      </div>
    </section>
    """
  end
end
