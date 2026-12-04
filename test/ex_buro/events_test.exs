defmodule ExBuro.EventsTest do
  use ExUnit.Case, async: true

  alias ExBuro.Events
  alias ExBuro.Events.Event
  alias ExBuro.Test.{File, Files}

  test "a process that subscribes twice gets each event once" do
    params = %{org_id: 100}
    file = %File{id: 1, org_id: 100}
    :ok = Events.subscribe(Files, params)
    :ok = Events.subscribe(Files, params)

    Events.publish(Files, :create, nil, file)
    assert_receive %Event{resource: Files, action: :create, old: nil, new: ^file}
    refute_receive %Event{}

    Events.unsubscribe(Files, params)
    Events.publish(Files, :delete, file, nil)
    assert_receive %Event{action: :delete}

    Events.unsubscribe(Files, params)
    Events.unsubscribe(Files, params)
    Events.publish(Files, :delete, file, nil)
    refute_receive %Event{}
  end

  test "an event goes to the topics of the old and of the new entity" do
    old = %File{id: 2, org_id: 201}
    new = %{old | org_id: 202}
    :ok = Events.subscribe(Files, %{org_id: 201})
    :ok = Events.subscribe(Files, %{org_id: 202})

    Events.publish(Files, :update, old, new, actor: "me")

    assert_receive %Event{action: :update, old: ^old, new: ^new, actor: "me"}
    assert_receive %Event{action: :update, old: ^old, new: ^new, actor: "me"}
    refute_receive %Event{}
  end

  test "topic/2 and topics/2 use the name and the topic keys of the resource" do
    assert Events.topic(Files, %{org_id: 1}) == "File/id:*/org_id:1"

    assert Events.topics(Files, [nil, %File{id: 7, org_id: 1}]) == [
             "File/id:7/org_id:1",
             "File/id:7/org_id:*",
             "File/id:*/org_id:1",
             "File/id:*/org_id:*"
           ]
  end

  describe "notify/4" do
    setup do
      :ok = Events.subscribe(Files, %{org_id: 400})
      old = %File{id: 4, org_id: 400, name: "a"}
      %{old: old, new: %{old | name: "b"}}
    end

    test "sends the event of a successful result and returns it", %{old: old, new: new} do
      assert {:ok, ^old} = Events.notify({:ok, old}, Files, :create, actor: 1)
      assert_receive %Event{action: :create, old: nil, new: ^old, actor: 1}

      assert {:ok, ^new, ^old} = Events.notify({:ok, new, old}, Files, :update)
      assert_receive %Event{action: :update, old: ^old, new: ^new, actor: nil}

      assert {:ok, ^new} = Events.notify({:ok, new}, Files, :delete)
      assert_receive %Event{action: :delete, old: ^new, new: nil}
    end

    test "unwraps the result of a transaction", %{old: old, new: new} do
      assert {:ok, ^old} = Events.notify({:ok, {:ok, old}}, Files, :create)
      assert_receive %Event{action: :create, new: ^old}

      assert {:ok, ^new, ^old} = Events.notify({:ok, {:ok, new, old}}, Files, :update)
      assert_receive %Event{action: :update, old: ^old, new: ^new}

      assert {:error, :no} = Events.notify({:ok, {:error, :no}}, Files, :delete)
      refute_receive %Event{}
    end

    test "returns any other result untouched", %{old: old} do
      assert {:error, :no} = Events.notify({:error, :no}, Files, :create)
      assert {:ok, ^old} = Events.notify({:ok, old}, Files, :update)
      refute_receive %Event{}
    end
  end

  test "notify_all/2 sends one event per change" do
    old = %File{id: 3, org_id: 300, name: "a"}
    new = %{old | name: "b"}
    :ok = Events.subscribe(Files, %{org_id: 300})

    assert :ok =
             Events.notify_all(
               [{Files, :create, old}, {Files, :update, new, old}, {Files, :delete, new}],
               actor: 9
             )

    assert_receive %Event{action: :create, new: ^old, actor: 9}
    assert_receive %Event{action: :update, new: ^new, old: ^old, actor: 9}
    assert_receive %Event{action: :delete, new: nil, old: ^new, actor: 9}
  end
end
