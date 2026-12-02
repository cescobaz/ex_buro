defmodule ExBuro.Events do
  @moduledoc """
  Sends the events of a transaction that wrote several entities.
  """

  @doc """
  Sends one event per entry of `changes`, each `{events_module, action,
  entity}` (`{events_module, :update, new, old}` for an update), with the
  options `opts` of the event. Returns `:ok`.

      ExBuro.Events.notify_all([{MyApp.Bots.Events, :create, bot}], actor: user_id)
  """
  def notify_all(changes, opts \\ []) when is_list(changes) do
    Enum.each(changes, fn
      {events, :update, new, old} -> events.notify({:ok, new, old}, :update, opts)
      {events, action, entity} -> events.notify({:ok, entity}, action, opts)
    end)
  end
end
