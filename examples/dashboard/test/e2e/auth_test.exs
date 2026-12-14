defmodule Dashboard.AuthTest do
  use NexExamplesTestSupport.Case, port: 4202, env: [{"MIX_ENV", "test"}]

  test "favicon requests do not leave an authentication error on the login page", %{
    client: client
  } do
    {home, jar} = HTTP.get(client, "/")
    assert_status(home, 200)
    {favicon, jar} = HTTP.get(client, "/favicon.ico", jar: jar)
    assert favicon.status in [200, 404]
    refute HTTP.header(favicon, "location")
    {login, _} = HTTP.get(client, "/login", jar: jar)
    assert_status(login, 200)
    refute login.body =~ "Please sign in to continue."
  end

  test "login validates CSRF and credentials, preserves the session and revokes it on logout", %{
    client: client
  } do
    credentials = %{email: "admin@example.test", password: "eight letters"}
    {signup, jar} = HTTP.get(client, "/signup")

    {created, _} =
      HTTP.post(client, "/api/signup",
        jar: jar,
        headers: HTTP.nex_headers(signup.body),
        form: Map.put(credentials, :name, "Admin User")
      )

    assert_redirect(created, "/dashboard")

    # Use a fresh visitor so registration cannot supply the login session.
    {private, jar} = HTTP.get(client, "/dashboard")
    assert_redirect(private, "/login")
    {login, jar} = HTTP.get(client, "/login", jar: jar)
    assert_status(login, 200)
    assert login.body =~ "Please sign in to continue."
    {forbidden, _} = HTTP.post(client, "/api/login", jar: jar, form: credentials)
    assert_status(forbidden, 403)

    csrf =
      first_attr(login.body, ~s(form[action="/api/login"] input[name="_csrf_token"]), "value")

    {rejected, jar} =
      HTTP.post(client, "/api/login",
        jar: jar,
        form: %{email: credentials.email, password: "incorrect", _csrf_token: csrf}
      )

    assert_status(rejected, 302)
    assert_redirect(rejected, "/login")
    {retry, jar} = HTTP.get(client, "/login", jar: jar)
    assert retry.body =~ "Invalid email or password."
    refute retry.body =~ "Please sign in to continue."

    {accepted, jar} =
      HTTP.post(client, "/api/login",
        jar: jar,
        headers: HTTP.nex_headers(retry.body),
        form: credentials
      )

    assert_redirect(accepted, "/dashboard")
    {board, jar} = HTTP.get(client, "/dashboard", jar: jar)
    assert_status(board, 200)
    assert board.body =~ "Welcome back, Admin User."
    {again, jar} = HTTP.get(client, "/dashboard", jar: jar)
    assert_status(again, 200)
    assert again.body =~ credentials.email
    refute again.body =~ "Welcome back"

    {home, jar} = HTTP.get(client, "/", jar: jar)
    assert home.body =~ "Open dashboard"

    {logout, jar} =
      HTTP.post(client, "/api/logout", jar: jar, headers: HTTP.nex_headers(home.body))

    assert_redirect(logout, "/")
    {signed_out, jar} = HTTP.get(client, "/", jar: jar)
    assert signed_out.body =~ "You have been signed out."
    refute signed_out.body =~ "Open dashboard"
    {private, _} = HTTP.get(client, "/dashboard", jar: jar)
    assert_redirect(private, "/login")
  end
end
