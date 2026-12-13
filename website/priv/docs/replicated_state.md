# Replicated page and session state

Set `state_node: :mnesia` to share `Nex.Store` and `Nex.Session` across an existing Erlang cluster. Three disk replicas can serve requests after one node fails. Local ETS remains the default. A node name such as `:web1@host1` selects the single ETS owner mode. Switching modes does not migrate data.

## Prepare the cluster

1. Include the OTP application `:mnesia` in the **host application's** `extra_applications` in `mix.exs` alongside its existing entries. Rebuild the release. Nex does not start Mnesia by default. No Hex package is required.
2. Use stable distributed node names, a shared Erlang cookie and a trusted private network. Give each node its own persistent, writable Mnesia directory. For example, pass `-mnesia dir '"/var/lib/my_app/mnesia"'` as Erlang VM arguments before boot. Protect these files as session data. Keep clocks synchronized and use the same build, session settings and `SECRET_KEY_BASE` on every node.
3. Use a shared disk schema. For a **new** cluster only, boot the connected nodes with Mnesia and the web application stopped. Run the following once on one node, substituting your actual distributed names. Skip schema creation on an existing Mnesia cluster.

```elixir
nodes = [:web1@host1, :web2@host2, :web3@host3]
:ok = :mnesia.create_schema(nodes)
```

4. Start Mnesia on every node before starting Nex. For example, run `Application.ensure_all_started(:mnesia)` in each maintenance shell. Check that all target nodes appear in `:mnesia.system_info(:running_db_nodes)`. With Nex code available, run this once on a member.

```elixir
Nex.ReplicatedState.provision!([:web1@host1, :web2@host2, :web3@host3])
```

This creates the majority-enabled set `:nex_replicated_state` with a disk copy on each listed node. Provision at least three nodes. Each web node must be a replica. Repeated creation raises an error. Use a separate schema per application.

5. Add the server child to your application supervisor on each node. Arrange for cluster connectivity and Mnesia readiness before this child starts.

```elixir
{Nex.Server, app_module: MyApp, state_node: :mnesia}
```

The same option works with `Nex.Supervisor` for a separately managed listener. Startup waits up to five seconds for the table and checks its schema, replication settings and majority. Nex never creates a replacement table on startup.

## Failure behavior and limits

- Page IDs and session IDs use separate keys. Each operation uses a transaction with a write lock because reads can remove expired rows or renew session expiry. Keep update callbacks pure because transactions may retry. Expired records are removed on access and by periodic scans. Each replica runs cleanup, which can contend with requests on large tables.
- Mnesia enforces majority writes. Nex also checks the local view of active replicas before each transaction and rejects reads and writes when it sees no majority. There is no ETS fallback. Background cleanup logs a warning and waits for its next interval on transaction failure.
- Failure detection takes time. Requests can block or fail during membership changes. The active replica check cannot guarantee linearizable reads during a network split. Monitor Mnesia partition events, keep isolated nodes out of traffic and verify replica consistency before returning them to service. Nex does not reconcile partitions, manage membership or route traffic.
- Disk copies retain data in memory and on disk. Plan for the full table on each node. Keep business records in your application database. Static caches and other local state are outside this table.

Run `mix test test/nex/replicated_state_test.exs` from the framework directory to exercise three local BEAM nodes with temporary disk schemas, concurrent updates, expiry, deletion, one-node loss and minority rejection.
