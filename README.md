# ExBuro

Errors, events and resources on top of [durc](https://github.com/cescobaz/durc).

- `ExBuro.Errors` and `ExBuro.Errors.Error`: one error struct, built with
  the location of the call, translated with Gettext, logged
- `ExBuro.Crud` and `ExBuro.Api`: the results of a durc CRUD module and of a
  `Req` request, mapped to that error
- `ExBuro.Events.PubSub` and `ExBuro.Events.Event`: a `Durc.Events.Adapter`
  on `Phoenix.PubSub`, with one message for every change
- `ExBuro.Resource`: one `use` gives a resource its CRUD module, its events
  module and the functions of its context, each checked by an auth module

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

The events adapter:

```elixir
defmodule MyApp.Events.Adapter do
  use ExBuro.Events.PubSub, pubsub: MyApp.PubSub
end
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
  def authorize(:internal, _organization_id, _permission), do: :ok

  def authorize({:user_id, id}, organization_id, permission),
    do: MyApp.Members.authorize(id, organization_id, permission)
end
```

A resource:

```elixir
defmodule MyApp.Files do
  use ExBuro.Resource,
    repo: MyApp.Repo,
    auth: MyApp.Auth,
    adapter: MyApp.Events.Adapter,
    schema: MyApp.Files.File,
    name: "File",
    topic_keys: [:id, :organization_id],
    params: [organization_id: :required, id: :optional],
    scope: :organization_id,
    permissions: [read: :file_read, write: :file_write]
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
