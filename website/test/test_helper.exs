ExUnit.start()
Nex.Test.ensure_runtime()

{:ok, _} =
  Nex.Supervisor.start_link(app_module: NexWebsite, src_path: Path.expand("../src", __DIR__))
