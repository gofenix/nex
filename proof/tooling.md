# Installer and Mix task proofs

Run `scripts/prove.sh proof/tooling.exs` with the repository's pinned Lynx and Lean versions. The two law groups compile selected expressions from the current Elixir source. The selectors require a unique match for each expression. External results enter as arguments, and call observations expose the original argument expressions. These are conditional statements about individual decisions. They do not establish that execution reaches a decision or that an external operation succeeds.

## Installer

Paths below are relative to `installer/lib/`.

| Source | Checked scope | Outside the proof |
| --- | --- | --- |
| `nex/new/generator.ex` | A nil local lookup preserves arbitrary assigns. With a fixed local root and a two-key map, an arbitrary relative value replaces the root and preserves the app name. | The lookup and relative path are independent inputs. Changing directories, computing paths, creating directories and writing files require filesystem behavior. |
| `nex/new/template.ex` | Exact starter directory lists before skill directories and path joining. For singleton common and starter lists with arbitrary entries and support tail, file selection preserves common–starter–support order for both starters. | Actual file-list attributes and other list lengths, EEx compilation, embedded assets, path resolution and rendered contents. |
| `nex/new/options.ex` | For any existing file list, basic keeps it and SaaS prepends the NexBase requirement. | Argument parsing, the initial file list, name validation, checkout existence and working directory changes. |
| `nex/new/messages.ex` | The source delegate must target Legacy. Recompiling its signature against a tuple recorder checks argument order and the default dot path for arbitrary inputs. | The recorder accepts all terms. It does not check Legacy's guards or render the message. |
| `nex/new/legacy.ex` | Both boolean cases of the dependency command in the success message. | Other text, interpolation, environment reads and regex validation. |
| `mix/tasks/nex.new.ex` | The installation failure retry path selects the supplied name for dot and the supplied join result for the example base apps. Both values vary freely. | Path joining, Git, dependency fetching, command exit handling and shell output. |

## Framework

Paths below are relative to `framework/lib/mix/tasks/`.

| Source | Checked scope | Outside the proof |
| --- | --- | --- |
| `nex.dev.ex` | The server call passes arbitrary arguments unchanged with the development environment. | The call target is checked structurally. Server execution is excluded. |
| `nex.start.ex` | The server call passes arbitrary arguments unchanged with the production environment. | The same call boundary applies. |
| `nex.server.ex` | The development predicate composed with the mode label for dev and prod. Given filesystem results, a missing or empty dependency directory triggers the failure condition and a nonempty listing clears it. | Filesystem reads, listener parsing, exception handling, application startup, sockets and process lifetime. |
| `nex.build.ex` | The relaunch predicate for development with an unset override or any explicit binary value, and production with any override. | Environment reads, subprocess launch, compilation, generated modules, manifest writes and cleanup. |
| `nex.routes.ex` | A nil manifest selects arbitrary discovery results. Empty and nonempty lists take precedence, with arbitrary head and tail. | Manifest retrieval, discovery, traversal, formatting and JSON output. |
| `nex.check.ex` | The extracted compile clauses select the quiet shell for true and direct compile for false or nil. | The observation records the shell argument or task name. It does not execute compilation, prove shell restoration or validate diagnostics. |

Lynx warns about fixed examples for directory lists, dependency instructions, mode labels and JSON dispatch. Those laws enumerate the stated cases only. Variable laws quantify over canonical Lynx terms subject to their explicit assumptions. No production module is replaced at runtime.
