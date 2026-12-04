if Code.ensure_loaded?(Phoenix.PubSub) do
  defmodule ExBuro.Events.PubSub do
    @moduledoc """
    An `ExBuro.Events` on `Phoenix.PubSub`.

        use ExBuro.Resource, events: {ExBuro.Events.PubSub, pubsub: MyApp.PubSub}

    Subscriptions are counted per process: a process that subscribes twice
    to a topic gets each event once, and stays subscribed until it has
    unsubscribed twice.

    ## Options

      * `:pubsub` - the name of the `Phoenix.PubSub`. Required.
    """

    @behaviour ExBuro.Events

    @doc """
    Sends `event` to every topic of `topics`. Returns `:ok`.
    """
    @impl true
    def publish(topics, event, opts) do
      pubsub = Keyword.fetch!(opts, :pubsub)
      for topic <- topics, do: Phoenix.PubSub.broadcast(pubsub, topic, event)
      :ok
    end

    @doc """
    Subscribes the calling process to `topic`, or counts one more
    subscription when it is already subscribed. Returns `:ok`.
    """
    @impl true
    def subscribe(topic, opts) do
      pubsub = Keyword.fetch!(opts, :pubsub)
      count = Process.get({__MODULE__, pubsub, topic}, 0)
      if count == 0, do: :ok = Phoenix.PubSub.subscribe(pubsub, topic)
      Process.put({__MODULE__, pubsub, topic}, count + 1)
      :ok
    end

    @doc """
    Takes one subscription of the calling process to `topic` away, and
    unsubscribes it when it was the last. Returns `:ok`.
    """
    @impl true
    def unsubscribe(topic, opts) do
      pubsub = Keyword.fetch!(opts, :pubsub)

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
