alias ExBuro.Test.Repo

Application.put_env(:ex_buro, Repo, database: ":memory:", pool_size: 1, log: false)

{:ok, _} = Repo.start_link()

{:ok, _} =
  Supervisor.start_link([{Phoenix.PubSub, name: ExBuro.Test.PubSub}], strategy: :one_for_one)

Repo.query!("""
CREATE TABLE files (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT,
  org_id INTEGER
)
""")

ExUnit.start()
