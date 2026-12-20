defmodule Nex.Upload do
  @moduledoc "Validation and disk storage for uploaded files."

  @type upload :: %Plug.Upload{}
  @type result :: {:ok, String.t()} | {:error, String.t()}
  @doc "Saves an upload using its basename, with directory components stripped."
  def save(%Plug.Upload{path: source, filename: filename}, dir) do
    filename = Path.basename(filename)
    with :ok <- file_result(File.mkdir_p(dir), "Cannot create directory"),
         :ok <- file_result(File.cp(source, Path.join(dir, filename)), "Cannot copy file") do
      {:ok, "/#{dir}/#{filename}"}
    end
  end
  @doc "Saves an upload under a timestamped name with an optional prefix."
  @spec save(upload(), String.t(), keyword()) :: result()
  def save(%Plug.Upload{filename: filename} = upload, dir, opts) do
    ext = Path.extname(filename)
    name =
      "#{Keyword.get(opts, :prefix, "")}#{Path.basename(filename, ext)}_#{:os.system_time()}#{ext}"
    save(%{upload | filename: name}, dir)
  end
  @doc "Checks the optional `:max_size`, `:types`, and `:exts` constraints."
  @spec validate(upload() | nil, keyword()) :: :ok | {:error, String.t()}
  def validate(nil, _opts), do: {:error, "No file uploaded"}

  def validate(%Plug.Upload{} = upload, opts) do
    with :ok <- validate_size(upload.path, Keyword.get(opts, :max_size)),
         :ok <- allowed(upload.content_type, Keyword.get(opts, :types), "file type") do
      validate_ext(upload.filename, Keyword.get(opts, :exts))
    end
  end
  defp validate_ext(_name, nil), do: :ok
  defp validate_ext(name, exts),
    do: allowed(String.downcase(Path.extname(name)), exts, "file extension")
  defp file_result(:ok, _context), do: :ok
  defp file_result({:error, reason}, context), do: {:error, "#{context}: #{inspect(reason)}"}
  defp validate_size(_path, nil), do: :ok
  defp validate_size(path, max) do
    case File.stat(path) do
      {:ok, %{size: size}} when size > max -> {:error, "File too large. Maximum size is #{max} bytes"}
      {:ok, _} -> :ok
      {:error, _} -> {:error, "Cannot determine file size"}
    end
  end
  defp allowed(_value, nil, _label), do: :ok
  defp allowed(value, list, label) do
    if value in list,
      do: :ok,
      else: {:error, "Invalid #{label}. Allowed: #{Enum.join(list, ", ")}"}
  end
end
