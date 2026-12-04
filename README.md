# ExBuro

Errors, events and resources on top of [durc](https://github.com/cescobaz/durc).

- `ExBuro.Errors` and `ExBuro.Errors.Error`: one error struct, built with
  the location of the call, translated with Gettext, logged
- `ExBuro.Crud` and `ExBuro.Api`: the results of a durc CRUD module and of a
  `Req` request, mapped to that error
- `ExBuro.Events`, `ExBuro.Events.Event` and `ExBuro.Events.PubSub`: the
  events of the resources, one message for every change, on `Phoenix.PubSub`
- `ExBuro.Resource`: one `use` gives a resource its CRUD module, its events
  and the functions of its context, each checked by an auth module

## Installation

```elixir
def deps do
  [
    {:ex_buro, github: "cescobaz/ex_buro"}
  ]
end
```

`gettext`, `phoenix_pubsub` and `req` are optional: add the ones of the
modules you use.

## Usage

The errors of the application, with their Gettext backend:

```elixir
defmodule MyApp.Errors do
  use ExBuro.Errors, gettext: MyApp.Gettext
end

require MyApp.Errors

error = MyApp.Errors.new(:not_found, %{message: "File %{id} not found", details: %{id: 7}})
MyApp.Errors.translate(error)
#=> "File 7 not found"
```

The library does not translate. The messages of its own errors are
translated by the backend of the application, like the ones of
`Ecto.Changeset`: add them to its `errors.pot`.

```
## From ExBuro
msgid "Something went wrong"
msgstr ""

msgid "Not found"
msgstr ""

msgid "Invalid data"
msgstr ""
```

The auth module, an `ExBuro.Resource.Auth`. It decides what an `auth:` is:

```elixir
defmodule MyApp.Auth do
  @behaviour ExBuro.Resource.Auth

  @impl true
  def pop!(opts) do
    {auth, opts} = Keyword.pop(opts, :auth)
    auth || raise ArgumentError, "expected auth:"
    {auth, opts}
  end

  @impl true
  def event(:internal), do: [actor: nil]
  def event({:user_id, id}), do: [actor: id]

  @impl true
  def authorize(:internal, _action, _target, _opts), do: :ok

  def authorize({:user_id, id}, action, target, opts),
    do: MyApp.Members.authorize(id, target.organization_id, opts[action])
end
```

`target` is always a validated struct: the query of a read
(`MyApp.Files.Crud.Query`, the cast params), or the entity of a write. A
create is checked on the entity to create, an update on the entity before
and after, so an entity can't move to a scope the user has not.

A resource:

```elixir
defmodule MyApp.Files do
  use ExBuro.Resource,
    repo: MyApp.Repo,
    auth: {MyApp.Auth, read: :file_read, create: :file_write, update: :file_write, delete: :file_write},
    events: {ExBuro.Events.PubSub, pubsub: MyApp.PubSub},
    schema: MyApp.Files.File,
    name: "File",
    topic_keys: [:id, :organization_id],
    params: [organization_id: :required, id: :optional]
end

auth = [auth: {:user_id, user.id}]

:ok = MyApp.Files.subscribe(%{organization_id: "o1"}, auth)
{:ok, file} = MyApp.Files.create(%{name: "a.txt", organization_id: "o1"}, auth)
{:ok, [file]} = MyApp.Files.get_many(%{organization_id: "o1"}, auth)
{:ok, file, old} = MyApp.Files.update(file.id, %{name: "b.txt"}, auth)
{:ok, file} = MyApp.Files.delete(file, auth)
{:error, %ExBuro.Errors.Error{reason: :not_found}} = MyApp.Files.get(%{organization_id: "o1", id: file.id}, auth)
```

Every write sends an `ExBuro.Events.Event` to the subscribers.

## License

MIT
