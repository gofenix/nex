defmodule Dashboard.Pages.Document do
  use Nex

  def render(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="UTF-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1.0" />
        <title>{@title}</title>
        <link href="/static/nex.css" rel="stylesheet" />
        <link href="/static/workspace.css" rel="stylesheet" />
      </head>
      <body>{raw(@inner_content)}</body>
    </html>
    """
  end
end
