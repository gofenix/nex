# Validate input

Use `Nex.Validator.validate/2` with two maps. The first contains input values, the second lists the rules for each field. Form field names are strings. Match those keys in the schema.

## Check a submitted form

In a [LiveView form](/docs/tutorial_03_forms), initialize `errors: []` and `todos: []` on mount. Bind `phx-submit="add_todo"` to the form.

```elixir
def add_todo(params, state) do
  rules = %{"title" => [:required, :string, min: 1, max: 120]}

  case Nex.Validator.validate(params, rules) do
    {:ok, %{"title" => title}} ->
      %{todos: [title | state.todos], errors: []}

    {:error, errors} ->
      %{errors: errors}
  end
end
```

Display failures with `<p :for={{field, message} <- @errors}>{field} {message}</p>`. In HTTP handlers, check that `req.body` is a map before passing it to the validator.

## Understand the result

Success returns `{:ok, params}` with the original values. A failure returns `{:error, [{field, message}, ...]}`. The validator does not cast strings or drop extra fields. Parse numbers yourself and explicitly choose the fields to save.

- `:required` rejects missing values and empty strings. Trim whitespace separately when needed.
- `:string`, `:number` and `:boolean` check the input type.
- `{:min, n}` and `{:max, n}` compare numbers or string lengths.
- `:email`, `:url` and `{:format, regex}` check text formats. Verify the input is a string first.
- `{:in, allowed}` checks membership in a list.

For a custom rule use a tuple such as `{fn value -> if value == "root", do: {:error, "reserved"}, else: :ok end, []}`. A two-argument callback receives the options as its second argument. Custom rules skip nil values.
