defmodule Blog.Pages.Document do
  use Nex

  def render(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <title>{@title} · Fieldnotes</title>
        <link rel="stylesheet" href="/static/nex.css" />
        <link rel="stylesheet" href="/static/blog.css" />
      </head>
      <body>{raw(@inner_content)}</body>
    </html>
    """
  end
end
