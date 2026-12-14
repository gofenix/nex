# File uploads

For a browser upload over HTTP, use a multipart form on a plain server-rendered page. Save this example in `src/pages/profile.ex`. Change `MyApp` to your project module.

```elixir
defmodule MyApp.Pages.Profile do
  use Nex

  def render(assigns) do
    ~H"""
    <form method="post" action="/profile/upload" enctype="multipart/form-data">
      <input type="file" name="avatar" accept="image/png" required />
      <button>Upload</button>
    </form>
    """
  end

  def upload(req) do
    with %{"avatar" => %Plug.Upload{} = file} <- req.body,
         :ok <- Nex.Upload.validate(file, max_size: 5_000_000, types: ["image/png"], exts: [".png"]) do
      name = Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false) <> ".png"

      case Nex.Upload.save(%{file | filename: name}, "data/uploads") do
        {:ok, _path} -> Nex.redirect("/profile")
        {:error, _reason} -> Nex.status(500, "Could not store file")
      end
    else
      _ -> Nex.status(422, "Choose a PNG file up to 5 MB")
    end
  end
end
```

## Validate and store

The multipart parser places a temporary `Plug.Upload` in `req.body["avatar"]`. Save it during the request. The validator checks file size in bytes, the supplied content type and the lowercase filename extension. The latter two are client-supplied metadata. Inspect the actual file contents before serving user uploads.

`Nex.Upload.save/2` creates the directory and copies the temporary file. The example generates a filename and stores it outside the public asset directory. Use durable storage when deploying containers. Check user permissions before allowing uploads or downloads.

See [HTTP forms](/docs/core_action_guide) for request handling and [authentication](/docs/authentication) for session checks.
