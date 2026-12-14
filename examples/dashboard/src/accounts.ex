defmodule Dashboard.Accounts do
  @min_password_length 8

  def current_user do
    with user_id when not is_nil(user_id) <- Nex.Session.get(:user_id),
         {:ok, user} <- get_user(user_id),
         do: Map.take(user, ~w(id name email)),
         else: (_ -> nil)
  end

  def get_user(user_id) do
    with {:ok, id} <- parse_id(user_id) do
      case find_user(:id, id) do
        {:ok, nil} -> {:error, "User not found."}
        result -> result
      end
    else
      {:error, reason} -> {:error, inspect(reason)}
    end
  end

  def register_user(attrs) do
    name = normalize_text(attrs["name"])
    email = normalize_email(attrs["email"])
    password = password_text(attrs["password"])

    with :ok <- validate_registration(name, email, password),
         {:ok, nil} <- find_user(:email, email),
         {:ok, _} <- insert_user(name, email, password) do
      find_user(:email, email)
    else
      {:ok, _user} -> {:error, "An account with that email already exists."}
      {:error, reason} -> {:error, reason}
    end
  end

  def authenticate_user(email, password) do
    with {:ok, %{"password_hash" => hash} = user} <- find_user(:email, normalize_email(email)),
         true <- Pbkdf2.verify_pass(password_text(password), hash) do
      {:ok, user}
    else
      _ -> {:error, "Invalid email or password."}
    end
  end

  def update_profile(id, name) when is_binary(name) do
    name = String.trim(name)

    if String.length(name) in 2..80 do
      NexBase.from("users")
      |> NexBase.eq(:id, id)
      |> NexBase.update(%{name: name, updated_at: timestamp()})
      |> NexBase.run()
    else
      {:error, "Enter a name between 2 and 80 characters."}
    end
  end

  def update_profile(_, _), do: {:error, "Name is required."}

  defp insert_user(name, email, password) do
    NexBase.from("users")
    |> NexBase.insert(%{
      name: name,
      email: email,
      password_hash: Pbkdf2.hash_pwd_salt(password),
      inserted_at: timestamp(),
      updated_at: timestamp()
    })
    |> NexBase.run()
  end

  defp validate_registration(name, email, password) do
    cond do
      name == "" ->
        {:error, "Name is required."}

      String.length(name) > 80 ->
        {:error, "Name must be at most 80 characters."}

      String.length(name) < 2 ->
        {:error, "Name must be at least 2 characters."}

      email == "" ->
        {:error, "Email is required."}

      not String.contains?(email, "@") ->
        {:error, "Email must look valid."}

      String.length(password) < @min_password_length ->
        {:error, "Password must be at least #{@min_password_length} characters."}

      true ->
        :ok
    end
  end

  defp find_user(field, value) do
    case NexBase.from("users") |> NexBase.eq(field, value) |> NexBase.limit(1) |> NexBase.run() do
      {:ok, [user]} -> {:ok, user}
      {:ok, []} -> {:ok, nil}
      {:error, reason} -> {:error, inspect(reason)}
    end
  end

  defp password_text(value) when is_binary(value), do: value
  defp password_text(_), do: ""
  defp normalize_text(value) when is_binary(value), do: String.trim(value)
  defp normalize_text(_), do: ""
  defp normalize_email(value), do: value |> normalize_text() |> String.downcase()
  defp timestamp, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  defp parse_id(value) when is_integer(value), do: {:ok, value}

  defp parse_id(value) when is_binary(value) do
    case Integer.parse(value) do
      {id, ""} -> {:ok, id}
      _ -> {:error, "Invalid identifier."}
    end
  end

  defp parse_id(_value), do: {:error, "Invalid identifier."}
end
