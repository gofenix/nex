defmodule NexWebsite.Pages.Document do
  use Nex
  alias NexWebsite.Components.{Footer, Nav}

  def render(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="color-scheme" content="light dark" />
        <title>{@title}</title>
        <meta name="description" content="Build Elixir web applications with Nex. Learn file-based routing, Phoenix LiveView events and JSON APIs through working examples." />
        <meta property="og:type" content="website" />
        <meta property="og:site_name" content="Nex" />
        <meta property="og:title" content={@title} />
        <meta property="og:description" content="An Elixir web framework with file-based routing, interactive LiveView pages and JSON APIs." />
        <meta name="twitter:card" content="summary" />
        <link rel="icon" href="/static/nex.svg" type="image/svg+xml" />
        <link rel="preload" href="/static/fonts/Geist-Variable.woff2" as="font" type="font/woff2" crossorigin="anonymous" />
        <link rel="stylesheet" href="/static/site.css" />
        <link rel="stylesheet" href="/static/docs.css" />
        <link rel="stylesheet" href="/static/demos.css" />
      </head>
      <body>
        <a href="#content" class="skip-link">Skip to content</a>
        <Nav.render />
        <div id="content" tabindex="-1">{raw(@inner_content)}</div>
        <Footer.render />
      </body>
    </html>
    """
  end
end
