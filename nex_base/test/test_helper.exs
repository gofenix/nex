ExUnit.start()

defmodule NexBase.TestRepo do
  import ExUnit.Callbacks, only: [start_supervised!: 1]

  def mem_conn do
    conn = NexBase.init(url: "sqlite::memory:", pool_size: 1)
    # Wait for the registered repo to stop before the next test reuses its name.
    start_supervised!({NexBase.Repo, conn})
    conn
  end
end
