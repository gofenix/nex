defmodule AuthDemo.Api.Authenticate do
  use Nex

  def post(req) do
    with :ok <- Nex.CSRF.validate(req) do
      email = req.body["email"]
      password = req.body["password"]

      if email == "admin@example.com" and password == "password" do
        Session.put(:user, %{"name" => "Admin User", "email" => email})
        Flash.put(:success, "Welcome back, Admin User!")
        Nex.redirect("/dashboard")
      else
        Flash.put(:error, "Invalid email or password.")
        Nex.redirect("/login")
      end
    else
      _ -> Nex.status(403)
    end
  end
end
