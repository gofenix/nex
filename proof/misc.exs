defmodule NexMiscProofTest do
  use ExUnit.Case
  use Lynx.Case

  laws "installer" do
    cutoff(&Kernel.inspect/1)
    cutoff(&Mix.raise/1)

    law(starter,
      ensures:
        Nex.New.Legacy.normalize_starter(nil) === :basic and
          Nex.New.Legacy.normalize_starter("basic") === :basic and
          Nex.New.Legacy.normalize_starter("saas") === :saas and
          Nex.New.Options.starter_label(:basic) === "" and
          Nex.New.Options.starter_label(:saas) === " (starter: saas)",
      proof: ~LEAN"rfl"
    )
  end

  laws "upload" do
    cutoff(&Nex.Upload.validate_size/2)
    cutoff(&Nex.Upload.validate_ext/2)
    cutoff(&Nex.Upload.allowed/3)
    cutoff(&Keyword.get/2)

    law(missing(options),
      ensures: Nex.Upload.validate(nil, options) === {:error, "No file uploaded"},
      proof: ~LEAN"rfl"
    )
  end

  laws "helper" do
    cutoff(&String.length/1)
    cutoff(&Keyword.get/3)
    cutoff(&String.slice/3)

    cutoff(&Date.from_iso8601/1)
    cutoff(&Calendar.strftime/2)
    cutoff(&Nex.Helpers.format_float/1)
    cutoff(&String.Chars.to_string/1)
    termination_suffix(&Nex.Helpers.format_date/1, ~LEAN"partial_fixpoint")
    termination_suffix(&Nex.Helpers.format_number/1, ~LEAN"partial_fixpoint")

    law(no_date,
      ensures: Nex.Helpers.format_date(nil) === "",
      proof: ~LEAN"simp [«no_date:ensures/0», Elixir.Nex.Helpers.«format_date/1»] <;> rfl"
    )

    law(no_number,
      ensures: Nex.Helpers.format_number(nil) === "0",
      proof: ~LEAN"simp [«no_number:ensures/0», Elixir.Nex.Helpers.«format_number/1»] <;> rfl"
    )

    law(null_values(length, opts),
      ensures: Nex.Helpers.truncate(nil, length, opts) === "",
      proof: ~LEAN"rfl"
    )
  end

  for {file, names} <- [
        {"validator", [:reject, :custom_result]},
        {"server", [:parse_host]}
      ] do
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/nex/#{file}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    for {:defp, _, [head, _]} = form <- body do
      fun =
        case head do
          {:when, _, [call | _]} -> elem(call, 0)
          call -> elem(call, 0)
        end

      if fun in names, do: Code.eval_quoted(form, [], __ENV__)
    end
  end

  laws "validation" do
    cutoff(&String.to_charlist/1)
    cutoff(&:inet.parse_strict_address/1)
    cutoff(&Kernel.inspect/1)
    cutoff(&ArgumentError.exception/1)
    law(local_host, ensures: parse_host("localhost") === {127, 0, 0, 1}, proof: ~LEAN"rfl")

    law(accepted(payload),
      ensures: custom_result({:ok, payload}) === nil and reject(true, payload) === nil,
      proof: ~LEAN"rfl"
    )

    law(rejected(message),
      ensures: reject(false, message) === {:error, message},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(propagated(message),
      ensures: custom_result({:error, message}) === {:error, message},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )
  end
end
