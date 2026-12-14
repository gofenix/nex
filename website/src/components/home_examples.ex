defmodule NexWebsite.Components.HomeExamples do
  use Nex
  alias NexWebsite.ExamplesCatalog

  def render(assigns) do
    ~H"""
    <section class="py-24 px-6 md:px-10" style="background: white; border-top: 1px solid #EBEBEB;">
      <div class="max-w-5xl mx-auto">
        <h2 class="text-center text-4xl font-bold mb-14" style="color: #111; letter-spacing: -0.03em;">
          Learn Nex by building
        </h2>
        <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
          <a
            :for={{example, index} <- Enum.with_index(ExamplesCatalog.all(), 1)}
            href={ExamplesCatalog.github_url(example.slug)}
            class="group flex flex-col p-6 rounded-lg bg-white"
            style="border: 1px solid #e5e5e5; text-decoration: none;"
          >
            <span class="font-mono text-xs mb-3" style="color: #666;">
              {String.pad_leading(Integer.to_string(index), 2, "0")}
            </span>
            <h3 class="text-xl font-semibold mb-2" style="color: #111;">{example.title}</h3>
            <p class="text-[15px] mb-6" style="color: #666;">{example.summary}</p>
            <span class="mt-auto text-sm font-medium group-hover:underline" style="color: #7B5FA8;">
              View source
            </span>
          </a>
        </div>
        <p class="mt-8 text-center text-sm">
          <a href="https://github.com/gofenix/nex/tree/main/showcase/bestof_ex" class="underline" style="color: #7B5FA8;">
            Explore the Best of Elixir showcase
          </a>
        </p>
      </div>
    </section>
    """
  end
end
