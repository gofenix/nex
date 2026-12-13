defmodule Nex.CSRF do
  @moduledoc "CSRF (Cross-Site Request Forgery) protection for Nex applications."

  require Logger

  @token_key "_csrf_token"
  @header_name "x-csrf-token"
  @salt "nex.csrf"
  @max_age 86_400
  @doc "Generates a new signed CSRF token for the current request."
  def generate_token do
    nonce = :crypto.strong_rand_bytes(16)
    token = Nex.Token.sign(Nex.Token.secret(:csrf), @salt, nonce)
    Process.put(:csrf_token, token)
    token
  end

  @doc "Gets the current CSRF token, generating one if needed."
  def get_token do
    with nil <- Process.get(:csrf_token), do: generate_token()
  end
  @doc "Returns an HTML hidden input tag with the CSRF token."
  def csrf_input_tag,
    do: {:safe, ~s(<input type="hidden" name="#{@token_key}" value="#{get_token()}" />)}
  @doc "Returns a CSRF meta tag for JavaScript clients."
  def meta_tag, do: {:safe, ~s(<meta name="csrf-token" content="#{get_token()}" />)}
  @doc "Validates the CSRF token submitted with a request."
  def validate(%Plug.Conn{req_headers: [{@header_name, token} | _]})
      when is_binary(token) and token != "", do: verify(token)
  def validate(conn) do
    case submitted_token(conn) do
      token when token in [nil, ""] -> {:error, :missing_token}
      token when is_binary(token) -> verify(token)
      _ -> {:error, :invalid_token}
    end
  end
  defp verify(token) do
    case Nex.Token.verify(Nex.Token.secret(:csrf), @salt, token, @max_age) do
      {:ok, _} -> :ok
      {:error, reason} -> invalid_token(reason)
    end
  end
  defp invalid_token(reason) do
    Logger.debug("[Nex.CSRF] " <> token_error(reason))
    {:error, :invalid_token}
  end
  defp token_error(:expired), do: "Token expired"
  defp token_error(reason), do: "Token invalid: #{inspect(reason)}"
  @doc "Checks if the request method requires CSRF validation."
  def protected_method?(method) when is_atom(method), do: method in [:post, :put, :patch, :delete]

  def protected_method?(method) when is_binary(method),
    do: String.downcase(method) in ["post", "put", "patch", "delete"]
  defp submitted_token(%Nex.Req{headers: headers, body: body}) do
    case Map.get(headers || %{}, @header_name) do
      token when token in [nil, ""] -> token_param(body)
      token -> token
    end
  end

  defp submitted_token(conn) do
    case List.keyfind(conn.req_headers, @header_name, 0) do
      {@header_name, token} when is_binary(token) and token != "" -> token
      _ -> token_param(conn.params)
    end
  end
  defp token_param(%Plug.Conn.Unfetched{}), do: nil
  defp token_param(%{} = params), do: Map.get(params, @token_key)
  defp token_param(_), do: nil
end
