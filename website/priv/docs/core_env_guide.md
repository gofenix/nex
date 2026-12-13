# Environment Configuration (Nex.Env)

Nex provides a simple yet powerful environment configuration system that not only automatically loads environment variables but also intelligently locates the project root directory in development environments.

## 1. Core Features

*   **Auto-loading**: Automatically searches for and loads the `.env` file in the root directory upon project startup.
*   **Multi-environment Support**: Nex loads `.env` first, then `.env.<environment>`, such as `.env.dev`. The later file takes precedence.
*   **Smart Root Directory Detection**: Uses the `Nex.Env.detect_project_root/1` algorithm to automatically handle path differences between development environments (like the `_build` directory) and source code directories.

## 2. Usage

You can safely retrieve configuration via `Nex.Env.get/2`.

### Example

Define in `.env`:
```bash
STRIPE_API_KEY=sk_test_12345
MAX_RETRY=5
```

Read in code:
```elixir
# Get string configuration
api_key = Nex.Env.get(:stripe_api_key)

# Provide a default value
retry_count = Nex.Env.get_integer(:max_retry, 3)
```

## 3. Smart Root Directory Detection

Under Mix, Nex derives the project root from the application build path. Outside Mix, it uses the executable directory when available and falls back to the working directory. You can also specify the root and environment explicitly with `Nex.Env.init(project_root: path, env: "prod")`.

## 4. Application Options

Keep deployment settings such as `PORT`, `DATABASE_URL`, and `SECRET_KEY_BASE` in the runtime environment or `.env`. Set framework options in your application startup code. If `mix nex.dev` or `mix nex.start` manages the Nex supervisor, configure the application options in `Application.start/2`:

```elixir
Nex.Config.configure(
  plugs: [Nex.RateLimit.Plug],
  rate_limit: [max: 100, window: 60]
)
```

When your application supervises Nex directly, pass the same options to its child spec:

```elixir
nex_opts = [
  app_module: MyApp,
  error_page_module: MyApp.ErrorPages
]

children = [{Nex.Supervisor, nex_opts}]
Supervisor.start_link(children, strategy: :one_for_one)
```

Pass `src_path` and `priv_dir` here when using non-default directories. See the [Nex v0.5.1 Contract](https://github.com/gofenix/nex/blob/main/NEX_CONTRACT.md) for configuration boundaries.

## 5. Best Practices

*   **Don't commit `.env` to Git**: You should ignore `.env` in your `.gitignore` and provide a `.env.example` template.
*   **Type Conversion**: Environment variables are always stored as strings. After reading, please convert them as needed using functions like `String.to_integer/1`.
*   **Production Environment**: Set deployment variables directly in Docker or on your cloud platform. Leave local dotenv files out of the deployment image so their values cannot replace the injected settings.
