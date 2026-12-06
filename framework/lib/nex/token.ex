defmodule Nex.Token do
  @moduledoc false

  require Logger

  @compile {:inline, signature: 3, check_secret: 2}
  @signature_size 43
  def secret(use) do
    case :os.getenv(~c"SECRET_KEY_BASE") do
      false -> default_secret(use)
      value -> check_secret(List.to_string(value), use)
    end
  end
  defp check_secret(secret, :session) when byte_size(secret) < 32 do
    raise """
    SECRET_KEY_BASE must be at least 32 characters.
    Current length: #{byte_size(secret)}

    You can generate one with: mix phx.gen.secret
    """
  end
  defp check_secret(secret, _use), do: secret
  defp default_secret(:csrf) do
    if Nex.Config.dev?(),
      do:
        Logger.warning(
          "[Nex.CSRF] SECRET_KEY_BASE not set — using insecure dev default. Set SECRET_KEY_BASE in production!"
        )
    "nex_dev_secret_key_base_do_not_use_in_production_replace_with_64_char_random_string"
  end
  defp default_secret(:session) do
    if Nex.Config.dev?() do
      "nex_dev_secret_key_base_do_not_use_in_production_#{node()}"
    else
      raise """
      SECRET_KEY_BASE environment variable is not set.

      Please set it in your .env file or production environment:

          SECRET_KEY_BASE=<random 64 character string>

      You can generate one with: mix phx.gen.secret
      """
    end
  end

  def sign(secret, salt, data) do
    timestamp = System.system_time(:second)
    payload = Base.url_encode64(<<timestamp::unsigned-64, data::binary>>, padding: false)
    payload <> "." <> signature(secret, salt, payload)
  end

  # Keep outstanding Phoenix tokens valid during an upgrade. New tokens have only two fields.
  def verify(secret, salt, <<"SFMyNTY.", _::binary>> = token, max_age) do
    Plug.Crypto.verify(secret, salt, token, max_age: max_age)
  end

  def verify(secret, salt, token, max_age) when is_binary(token) do
    with [payload, <<provided::binary-size(@signature_size)>>] <- :binary.split(token, "."),
         true <- Plug.Crypto.secure_compare(provided, signature(secret, salt, payload)),
         {:ok, <<timestamp::unsigned-64, data::binary>>} <-
           Base.url_decode64(payload, padding: false) do
      now = System.system_time(:second)
      cond do
        timestamp > now -> {:error, :invalid}
        max_age == :infinity or (max_age > 0 and now - timestamp <= max_age) -> {:ok, data}
        true -> {:error, :expired}
      end
    else
      _ -> {:error, :invalid}
    end
  end
  def verify(_secret, _salt, _token, _max_age), do: {:error, :invalid}
  defp signature(secret, salt, payload) do
    :crypto.mac(:hmac, :sha256, secret, [salt, ":", payload])
    |> Base.url_encode64(padding: false)
  end
end
