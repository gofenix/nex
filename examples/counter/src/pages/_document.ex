defmodule Counter.Pages.Document do
  use Nex

  def render(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="UTF-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1.0" />
        <title>{@title}</title>
        <link rel="stylesheet" href="/static/nex.css" />
        <link rel="stylesheet" href="/static/counter.css" />
      </head>
      <body>{raw(@inner_content)}</body>
    </html>
    """
  end
end
