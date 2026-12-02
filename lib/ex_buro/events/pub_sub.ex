if Code.ensure_loaded?(Phoenix.PubSub) do
  defmodule ExBuro.Events.PubSub do
    @moduledoc """
    A `Durc.Events.Adapter` on `Phoenix.PubSub`.

        defmodule MyApp.Events.Adapter do
          use ExBuro.Events.PubSub, pubsub: MyApp.PubSub
        end

    An event is an `ExBuro.Events.Event`, sent to every topic of the old and
    of the new entity; its actor is the `:actor` option of the event.
    Subscriptions are counted per process: a process that subscribes twice
    to a topic gets each event once, and stays subscribed until it has
    unsubscribed twice.

    ## Options

      * `:pubsub` - the name of the `Phoenix.PubSub`. Required.
    """

    alias ExBuro.Events.Event

    defmacro __using__(opts) do
      quote do
        use Durc.Events.Adapter

        @pubsub Keyword.fetch!(unquote(opts), :pubsub)

        @impl true
        def handle_event(events, action, old, new, opts),
          do:
            ExBuro.Events.PubSub.broadcast(
              @pubsub,
              topics(events, [old, new]),
              events,
              action,
              old,
              new,
              opts
            )

        @impl true
        def subscribe(events, params, _opts),
          do: ExBuro.Events.PubSub.subscribe(@pubsub, topic(events, params))

        @impl true
        def unsubscribe(events, params, _opts),
          do: ExBuro.Events.PubSub.unsubscribe(@pubsub, topic(events, params))
      end
    end

    @doc """
    Sends the `ExBuro.Events.Event` of the change to every topic of
    `topics`. Returns `:ok`.
    """
    def broadcast(pubsub, topics, events, action, old, new, opts) do
      event = %Event{resource: events, action: action, old: old, new: new, actor: opts[:actor]}
      for topic <- topics, do: Phoenix.PubSub.broadcast(pubsub, topic, event)
      :ok
    end

    @doc """
    Subscribes the calling process to `topic`, or counts one more
    subscription when it is already subscribed. Returns `:ok`.
    """
    def subscribe(pubsub, topic) do
      count = Process.get({__MODULE__, pubsub, topic}, 0)
      if count == 0, do: :ok = Phoenix.PubSub.subscribe(pubsub, topic)
      Process.put({__MODULE__, pubsub, topic}, count + 1)
      :ok
    end

    @doc """
    Takes one subscription of the calling process to `topic` away, and
    unsubscribes it when it was the last. Returns `:ok`.
    """
    def unsubscribe(pubsub, topic) do
      case Process.get({__MODULE__, pubsub, topic}, 0) do
        0 ->
          :ok

        1 ->
          Process.delete({__MODULE__, pubsub, topic})
          Phoenix.PubSub.unsubscribe(pubsub, topic)

        count ->
          Process.put({__MODULE__, pubsub, topic}, count - 1)
          :ok
      end
    end
  end
end
