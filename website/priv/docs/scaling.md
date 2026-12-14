# Scaling across nodes

A running LiveView belongs to one process on one node. A new connection can land on a different node and mount from scratch. Put durable records in a shared database and reload them on mount.

## Decide which data to share

- **Page state** such as a counter or a draft belongs to the connected view. Neither a shared session nor Mnesia replicates LiveView processes.
- **HTTP sessions, flash and page IDs** use local ETS by default. Sticky routing keeps a browser on one node while that node is healthy. Restarting it loses those entries.
- **Public HTML** uses a build snapshot and a per-node regeneration cache. Nodes can briefly show different versions. See [static rendering](/docs/static_rendering).
- **Rate limits** use local ETS. Enforce a cluster-wide policy separately if you need one.

## Choose a session strategy

For connected BEAM nodes, a [single state owner](/docs/core_state_guide) can serve the other nodes. The owner is a single point of failure. The checkout also provides [replicated state](/docs/replicated_state) for a provisioned Mnesia cluster with at least three durable replicas. Loss of a majority blocks access.

## Test a rollout

Share a stable signing secret across instances and forward WebSocket upgrades as described in [deployment](/docs/tutorial_06_deployment). Test sign-in, a page reload and a reconnect after draining one instance. Confirm persisted records return and that logged-out users cannot perform protected actions.
