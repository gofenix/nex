# Chat

Run these commands from this directory and open http://localhost:4000 in two tabs.

```sh
mix deps.get
mix nex.dev
```

Join with different nicknames. Type in one tab to see a typing indicator in the other.
Send a message, switch to **random**, and watch the online list update in **general**.
Nicknames are case-insensitive and identify guests, not authenticated accounts.

[The LiveView](src/pages/index.ex) subscribes to one Phoenix PubSub topic at a time.
Phoenix Presence tracks the connected users and their typing status. The server
owns the sender identity and room. [The room process](src/rooms.ex) keeps the latest
50 messages per room in memory on a single node.

Disconnecting removes the user from the online list. The same LiveView can reconnect
within 60 seconds to recover its nickname and room. A page reload creates a new
LiveView, so a previous nickname can remain reserved for up to 60 seconds.
Restarting the server clears the history and reservations.

Run `mix test` for the two-client WebSocket test. No external services are needed.
