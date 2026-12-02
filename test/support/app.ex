defmodule ExBuro.Test.Repo do
  use Ecto.Repo, otp_app: :ex_buro, adapter: Ecto.Adapters.SQLite3
end

defmodule ExBuro.Test.Gettext do
  use Gettext.Backend, otp_app: :ex_buro, priv: "test/support/gettext"
end

defmodule ExBuro.Test.Errors do
  use ExBuro.Errors, gettext: ExBuro.Test.Gettext
end

defmodule ExBuro.Test.PlainErrors do
  use ExBuro.Errors
end

defmodule ExBuro.Test.Adapter do
  use ExBuro.Events.PubSub, pubsub: ExBuro.Test.PubSub
end

# An auth is `:system` or `{:user, id, org_id, permissions}`.
defmodule ExBuro.Test.Auth do
  @behaviour ExBuro.Resource.Auth

  alias ExBuro.Errors.Error

  @impl true
  def pop!(opts) do
    case Keyword.pop(opts, :auth) do
      {nil, _opts} -> raise ArgumentError, "expected auth:"
      {auth, opts} -> {auth, opts}
    end
  end

  @impl true
  def event(:system), do: [actor: nil]
  def event({:user, id, _org_id, _permissions}), do: [actor: id]

  @impl true
  def authorize(:system, _action, _target, _opts), do: :ok

  def authorize({:user, _id, org_id, permissions}, action, target, opts) do
    cond do
      ExBuro.Resource.param(target, :org_id) != org_id -> {:error, Error.new(:not_found)}
      opts[action] in permissions -> :ok
      true -> {:error, Error.new(:forbidden)}
    end
  end
end

defmodule ExBuro.Test.File do
  use Ecto.Schema
  import Ecto.Changeset

  schema "files" do
    field(:name, :string)
    field(:org_id, :integer)
  end

  def changeset(file, attrs) do
    file
    |> cast(attrs, [:name, :org_id])
    |> validate_required([:name, :org_id])
  end
end

defmodule ExBuro.Test.Files do
  use ExBuro.Resource,
    repo: ExBuro.Test.Repo,
    auth:
      {ExBuro.Test.Auth,
       read: :file_read, create: :file_write, update: :file_write, delete: :file_write},
    adapter: ExBuro.Test.Adapter,
    schema: ExBuro.Test.File,
    name: "File",
    topic_keys: [:id, :org_id],
    params: [org_id: :required, id: :optional, search: {:optional, :string}],
    order_by: [asc: :id],
    filters: [search: {:search, [:name]}]
end
