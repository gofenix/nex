# Fieldnotes

A small journal built from local Markdown files. The archive, tag pages and JSON feed share one collection. All styles and fonts are local.

## Run

From `examples/blog` in the Nex checkout, use Elixir 1.18 or newer.

```sh
mix deps.get
mix nex.dev
```

Open [localhost:4000](http://localhost:4000). The home page shows the three newest posts. Follow **Posts** for the full archive or choose a tag to filter it.

## Publish an essay

Add a file such as `priv/posts/first-light.md`. Use a lowercase, URL-safe filename and tags. Separate each field with a blank line as shown below.

```markdown
# First light

2026-11-20

design writing

A short summary for the archive and search results.

The body begins here.

## A second section

More Markdown goes here.
```

The filename supplies the slug. The second paragraph is an ISO date and the third contains space-separated tags. Only use trusted Markdown from the project. Earmark renders HTML without sanitizing it.

| Path | Source and rendering |
| --- | --- |
| `/` and `/posts` | Recent and complete lists with 60-second revalidation |
| `/posts/[slug]` | Static essay with a canonical URL, description and Open Graph tags |
| `/tags/[tag]` | Static archive for each tag |
| `/about` | Static page |
| `/api/posts` | JSON metadata in newest-first order |

The shared document loads the stylesheets. The app layout supplies the Fieldnotes masthead and footer. Shared listing markup lives in `src/listing.ex`.

## Verify

```sh
mix nex.check
mix test --warnings-as-errors
MIX_ENV=prod mix nex.build
```

The HTTP test starts its own server on port 48711. Development previews read the Markdown directly. The production build enumerates slugs and tags and renders the static pages. Rebuild when adding or changing essays so the article pages and archives stay in sync.
