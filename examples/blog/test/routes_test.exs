defmodule Blog.RoutesTest do
  use ExUnit.Case

  test "all public paths can be generated" do
    assert %{ok: true, issues: [], routes: routes} = Nex.Check.run(app_module: Blog)
    assert Enum.map(routes.pages, & &1.path) == ~w(/ /about /posts /posts/[slug] /tags/[tag])
    assert [%{path: "/api/posts", methods: ["GET"]}] = routes.api
    assert Blog.Pages.Index.render_mode() == {:revalidate, 60}
    assert Blog.Pages.Posts.Slug.render_mode() == :static

    for params <- Blog.Pages.Posts.Slug.paths() do
      assert %{html: html} = Blog.Pages.Posts.Slug.mount(%Nex.Req{query: params})
      assert html =~ "<p>"
    end
  end
end
