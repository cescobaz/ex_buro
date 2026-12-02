defmodule ExBuro.EventsTest do
  use ExUnit.Case, async: true

  alias ExBuro.Events.Event
  alias ExBuro.Test.{Adapter, File, Files}

  test "a process that subscribes twice gets each event once" do
    params = %{org_id: 100}
    file = %File{id: 1, org_id: 100}
    :ok = Files.Events.subscribe(params)
    :ok = Files.Events.subscribe(params)

    Adapter.handle_event(Files.Events, :create, nil, file, [])
    assert_receive %Event{resource: Files.Events, action: :create, old: nil, new: ^file}
    refute_receive %Event{}

    Files.Events.unsubscribe(params)
    Adapter.handle_event(Files.Events, :delete, file, nil, [])
    assert_receive %Event{action: :delete}

    Files.Events.unsubscribe(params)
    Files.Events.unsubscribe(params)
    Adapter.handle_event(Files.Events, :delete, file, nil, [])
    refute_receive %Event{}
  end

  test "an event goes to the topics of the old and of the new entity" do
    old = %File{id: 2, org_id: 201}
    new = %{old | org_id: 202}
    :ok = Files.Events.subscribe(%{org_id: 201})
    :ok = Files.Events.subscribe(%{org_id: 202})

    Adapter.handle_event(Files.Events, :update, old, new, actor: "me")

    assert_receive %Event{action: :update, old: ^old, new: ^new, actor: "me"}
    assert_receive %Event{action: :update, old: ^old, new: ^new, actor: "me"}
    refute_receive %Event{}
  end

  test "notify_all/2 sends one event per change" do
    old = %File{id: 3, org_id: 300, name: "a"}
    new = %{old | name: "b"}
    :ok = Files.Events.subscribe(%{org_id: 300})

    assert :ok =
             ExBuro.Events.notify_all(
               [{Files.Events, :create, old}, {Files.Events, :update, new, old}],
               actor: 9
             )

    assert_receive %Event{action: :create, new: ^old, actor: 9}
    assert_receive %Event{action: :update, new: ^new, old: ^old, actor: 9}
  end
end
