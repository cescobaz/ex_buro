defmodule ExBuro.Events do
  @moduledoc """
  The events of the resources.

  A resource is a `use ExBuro.Resource` module. Its `:name` and
  `:topic_keys` name its topics (see `ExBuro.Events.Topics`), and its
  `:events` option is the module that carries the events: an
  implementation of this behaviour, like `ExBuro.Events.PubSub`.

      ExBuro.Events.subscribe(MyApp.Files, %{organization_id: "o1"})

      MyApp.Files.Crud.update(id, attrs)
      |> ExBuro.Events.notify(MyApp.Files, :update, actor: user_id)

  An event is an `ExBuro.Events.Event`, sent to every topic of the old and
  of the new entity.

  ## Transactions

      MyApp.Repo.transaction(fn -> MyApp.Files.Crud.update(id, attrs) end)
      |> ExBuro.Events.notify(MyApp.Files, :update)
      # {:ok, new, old} and the event when committed
      # {:error, reason} and no event when rolled back
  """

  alias ExBuro.Events.{Event, Topics}

  @typedoc "A `use ExBuro.Resource` module."
  @type resource :: module

  @type action :: :create | :update | :delete
  @type topic :: String.t()

  @doc """
  Sends `event` to every topic of `topics`. `opts` are the options given
  with the module to `use ExBuro.Resource`.
  """
  @callback publish(topics :: [topic], event :: %Event{}, opts :: keyword) :: any

  @doc """
  Subscribes the calling process to `topic`. `opts` are the options given
  with the module to `use ExBuro.Resource`.
  """
  @callback subscribe(topic, opts :: keyword) :: any

  @doc """
  Unsubscribes the calling process from `topic`. `opts` are the options
  given with the module to `use ExBuro.Resource`.
  """
  @callback unsubscribe(topic, opts :: keyword) :: any

  @doc """
  Sends the event of `action` on `resource` when `result` is the successful
  result of it, then returns `result`.

  The successful results are the ones of `Durc.Crud`:

    * `:create` - `{:ok, new}`
    * `:update` - `{:ok, new, old}`
    * `:delete` - `{:ok, old}`

  Any other result is returned untouched. The result of a transaction whose
  function returns one of these results, `{:ok, result}`, is unwrapped: the
  returned value is `result`.

  `opts` holds the `:actor` of the event.
  """
  @spec notify(result, resource, action, keyword) :: result when result: term
  def notify(result, resource, action, opts \\ [])

  def notify({:ok, {:ok, _} = result}, resource, action, opts) when action != :update,
    do: notify(result, resource, action, opts)

  def notify({:ok, {:ok, _, _} = result}, resource, :update, opts),
    do: notify(result, resource, :update, opts)

  def notify({:ok, {:error, _} = result}, _resource, action, _opts)
      when action in [:create, :update, :delete],
      do: result

  def notify({:ok, new} = result, resource, :create, opts) do
    publish(resource, :create, nil, new, opts)
    result
  end

  def notify({:ok, new, old} = result, resource, :update, opts) do
    publish(resource, :update, old, new, opts)
    result
  end

  def notify({:ok, old} = result, resource, :delete, opts) do
    publish(resource, :delete, old, nil, opts)
    result
  end

  def notify(result, _resource, action, _opts) when action in [:create, :update, :delete],
    do: result

  @doc """
  Sends one event per entry of `changes`, each `{resource, action, entity}`
  (`{resource, :update, new, old}` for an update), with the options `opts`
  of the event. Returns `:ok`.

      ExBuro.Events.notify_all([{MyApp.Bots, :create, bot}], actor: user_id)
  """
  def notify_all(changes, opts \\ []) when is_list(changes) do
    Enum.each(changes, fn
      {resource, :update, new, old} -> publish(resource, :update, old, new, opts)
      {resource, :create, new} -> publish(resource, :create, nil, new, opts)
      {resource, :delete, old} -> publish(resource, :delete, old, nil, opts)
    end)
  end

  @doc """
  Sends the `ExBuro.Events.Event` of `action` on `resource` to every topic
  of `old` and of `new` (`nil` for the missing one). Its actor is the
  `:actor` of `opts`. Returns `:ok`.
  """
  @spec publish(resource, action, old :: map | nil, new :: map | nil, keyword) :: :ok
  def publish(resource, action, old, new, opts \\ []) do
    %{events: events, events_opts: events_opts} = resource.__resource__()
    event = %Event{resource: resource, action: action, old: old, new: new, actor: opts[:actor]}
    events.publish(topics(resource, [old, new]), event, events_opts)
    :ok
  end

  @doc """
  Subscribes the calling process to the events of the entities of
  `resource` that match `params`.
  """
  @spec subscribe(resource, map) :: any
  def subscribe(resource, params) do
    %{events: events, events_opts: events_opts} = resource.__resource__()
    events.subscribe(topic(resource, params), events_opts)
  end

  @doc """
  Unsubscribes the calling process from the events of the entities of
  `resource` that match `params`.
  """
  @spec unsubscribe(resource, map) :: any
  def unsubscribe(resource, params) do
    %{events: events, events_opts: events_opts} = resource.__resource__()
    events.unsubscribe(topic(resource, params), events_opts)
  end

  @doc """
  Returns the topic of the entities of `resource` that match `params`. See
  `ExBuro.Events.Topics.topic/3`.
  """
  @spec topic(resource, map) :: topic
  def topic(resource, params) do
    %{name: name, topic_keys: keys} = resource.__resource__()
    Topics.topic(name, keys, params)
  end

  @doc """
  Returns every topic an event of an entity of `resource` is sent to,
  without duplicates. Takes an entity or a list of entities; a `nil` in the
  list is skipped. See `ExBuro.Events.Topics.topics/3`.
  """
  @spec topics(resource, map | [map | nil]) :: [topic]
  def topics(resource, entities) when is_list(entities) do
    %{name: name, topic_keys: keys} = resource.__resource__()

    entities
    |> Enum.reject(&is_nil/1)
    |> Enum.flat_map(&Topics.topics(name, keys, &1))
    |> Enum.uniq()
  end

  def topics(resource, entity), do: topics(resource, [entity])
end
