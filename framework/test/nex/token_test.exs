defmodule Nex.TokenTest do
  use ExUnit.Case, async: true

  alias Nex.Token

  @secret "test_secret_key_base_long_enough_for_hmac"

  test "round-trips binary data and rejects tampering and cross-salt tokens" do
    data = <<0, 1, 255>>
    token = Token.sign(@secret, "nex.csrf", data)
    [payload, mac] = String.split(token, ".")

    assert Token.verify(@secret, "nex.csrf", token, 10) == {:ok, data}
    assert Token.verify(@secret, "nex.session", token, 10) == {:error, :invalid}
    assert Token.verify(@secret, "nex.csrf", payload <> "x." <> mac, 10) == {:error, :invalid}
    assert Token.verify(@secret, "nex.csrf", token <> ".", 10) == {:error, :invalid}
  end

  test "rejects expired and future-dated tokens with valid signatures" do
    now = System.system_time(:second)

    assert Token.verify(@secret, "nex.csrf", token_at(now - 20), 10) == {:error, :expired}
    assert Token.verify(@secret, "nex.csrf", token_at(now + 20), 10) == {:error, :invalid}
  end

  defp token_at(time) do
    payload = Base.url_encode64(<<time::unsigned-64, "value">>, padding: false)
    mac = :crypto.mac(:hmac, :sha256, @secret, "nex.csrf:" <> payload)
    payload <> "." <> Base.url_encode64(mac, padding: false)
  end
end
