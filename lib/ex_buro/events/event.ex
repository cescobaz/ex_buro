defmodule ExBuro.Events.Event do
  @moduledoc """
  The message of a change of an entity.

    * `resource` - the events module of the resource, e.g. `MyApp.Bots.Events`
    * `action` - `:create`, `:update` or `:delete`
    * `old` - the entity before, `nil` for a create
    * `new` - the entity after, `nil` for a delete
    * `actor` - the id of the user who made the change, or `nil`
  """

  @enforce_keys [:resource, :action]
  defstruct [:resource, :action, :old, :new, :actor]
end
