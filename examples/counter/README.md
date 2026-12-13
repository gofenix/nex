# Counter Example

A simple counter application demonstrating Nex framework fundamentals: state management, LiveView events, and server-side rendering.

## Features

- Increment counter with + button
- Decrement counter with - button (won't go below 0)
- Reset counter to 0
- Server-side state management using LiveView assigns
- LiveView partial updates without page reload
- Beautiful Tailwind CSS styling with gradient backgrounds

## Getting Started

```bash
mix deps.get
mix nex.dev
```

Open http://localhost:4000

## How It Works

This example demonstrates:

1. **State Management** - Holds the count in the connected LiveView process until remount
2. **Events** - Buttons use `phx-click` to invoke `increment`, `decrement`, and `reset`
3. **Partial Updates** - Only the counter display updates, not the entire page
4. **Server-side Rendering** - All logic runs on the server, with the LiveView client supplied by Nex

## Code Structure

- `src/pages/index.ex` - Main page with counter display and button handlers
- `src/pages/_document.ex` - HTML document shell with Tailwind
- `src/application.ex` - Application supervisor setup

## Deployment

Deploy with Docker:

```bash
docker build -t counter .
docker run -p 4000:4000 counter
```
