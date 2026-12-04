defmodule ExBuro.ResourceTest do
  use ExUnit.Case

  alias ExBuro.Errors.Error
  alias ExBuro.Events.Event
  alias ExBuro.Test.{File, Files, Repo}

  @org 1
  @editor {:user, "u1", 1, [:file_read, :file_write]}
  @reader {:user, "u2", 1, [:file_read]}
  @stranger {:user, "u3", 2, [:file_read, :file_write]}

  setup do
    Repo.delete_all(File)
    {:ok, file} = Files.create(%{name: "a.txt", org_id: @org}, auth: :system)
    %{item: file}
  end

  test "it defines the CRUD and query modules" do
    assert Files.Crud.__durc__().query == Files.Crud.Query
    assert Files.__resource__().events == ExBuro.Events.PubSub
    assert Files.__resource__().repo == Repo
  end

  test "auth: is required by every function", %{item: file} do
    for call <- [
          fn -> Files.get(%{org_id: @org}, []) end,
          fn -> Files.get_many(%{org_id: @org}, []) end,
          fn -> Files.count(%{org_id: @org}, []) end,
          fn -> Files.contains(%{org_id: @org}, file, []) end,
          fn -> Files.subscribe(%{org_id: @org}, []) end,
          fn -> Files.create(%{}, []) end,
          fn -> Files.update(file, %{}, []) end,
          fn -> Files.delete(file, []) end
        ] do
      assert_raise ArgumentError, ~r/expected auth:/, call
    end
  end

  describe "a read" do
    test "is checked on the scope of the params", %{item: file} do
      params = %{org_id: @org}

      assert {:ok, [%File{}]} = Files.get_many(params, auth: @reader)
      assert {:ok, %File{}} = Files.get(%{"org_id" => @org, "id" => file.id}, auth: @reader)
      assert {:ok, 1} = Files.count(params, auth: @reader)
      assert {:ok, true} = Files.contains(params, file, auth: @reader)
      assert :ok = Files.subscribe(params, auth: @reader)
      Files.unsubscribe(params)

      for function <- [:get, :get_many, :count, :subscribe] do
        assert {:error, %Error{reason: :not_found}} =
                 apply(Files, function, [params, [auth: @stranger]])
      end
    end

    test "is checked on the validated params, a struct of the query module" do
      assert {:ok, %Files.Crud.Query{org_id: @org, id: 7} = query} =
               Files.Crud.Query.validate(%{"org_id" => "#{@org}", "id" => "7"})

      assert {:ok, ^query} = Files.Crud.Query.validate(query)
      assert :ok = Files.authorize(:read, query, @reader)
      assert {:ok, [%File{}]} = Files.get_many(%{query | id: nil}, auth: @reader)

      # the cast value is the one checked
      assert {:ok, [%File{}]} = Files.get_many(%{"org_id" => "#{@org}"}, auth: @reader)

      # invalid params are an error before the check
      assert {:error, %Error{reason: :unprocessable_entity, location: {Files, :get_many, 2, _}}} =
               Files.get_many(%{}, auth: @stranger)

      assert {:error, %Error{reason: :unprocessable_entity}} = Files.subscribe(%{}, auth: @reader)
      assert :ok = Files.unsubscribe(%{})
    end

    test "validates the params" do
      assert {:error, %Error{reason: :unprocessable_entity, details: details}} =
               Files.get_many(%{}, auth: :system)

      assert details.errors == %{org_id: ["can't be blank"]}

      assert {:error, %Error{reason: :unprocessable_entity}} =
               Files.get_many(%{org_id: @org, limit: -1}, auth: :system)

      assert {:ok, []} = Files.get_many(%{org_id: @org, search: "zzz"}, auth: :system)
      assert {:ok, [_]} = Files.get_many(%{org_id: @org, search: "a.t"}, auth: :system)
    end
  end

  describe "a write" do
    test "is checked on the scope of the attrs or of the entity", %{item: file} do
      assert {:error, %Error{reason: :forbidden}} =
               Files.create(%{name: "b", org_id: @org}, auth: @reader)

      assert {:error, %Error{reason: :forbidden}} =
               Files.update(file, %{name: "b"}, auth: @reader)

      assert {:error, %Error{reason: :not_found}} = Files.delete(file.id, auth: @stranger)
      assert Repo.reload(file).name == "a.txt"

      assert {:ok, %File{name: "b"}, %File{name: "a.txt"}} =
               Files.update(file.id, %{name: "b"}, auth: @editor)

      assert {:ok, %File{}} = Files.delete(file, auth: @editor)
      refute Repo.reload(file)
    end

    test "is checked on the entity it gives, before the errors of the changeset", %{item: file} do
      # a create: the stranger does not learn that the name is missing
      assert {:error, %Error{reason: :not_found}} =
               Files.create(%{name: "", org_id: @org}, auth: @stranger)

      assert {:error, %Error{reason: :unprocessable_entity}} =
               Files.create(%{name: "", org_id: @org}, auth: @editor)

      assert {:error, %Error{reason: :not_found}} = Files.create(%{name: "b"}, auth: @editor)

      # an update: the entity can't leave for a scope the user has not
      assert {:error, %Error{reason: :not_found}} =
               Files.update(file, %{org_id: 2}, auth: @editor)

      assert {:error, %Error{reason: :not_found}} =
               Files.update(file, %{org_id: @org}, auth: @stranger)

      assert Repo.reload(file).org_id == @org

      assert {:ok, %File{org_id: 2}, %File{org_id: @org}} =
               Files.update(file, %{org_id: 2}, auth: :system)
    end

    test "writes the changeset of the :changeset option", %{item: file} do
      rename = fn file, attrs -> Ecto.Changeset.cast(file, attrs, [:name]) end

      assert {:ok, %File{name: "b", org_id: @org}, _old} =
               Files.update(file, %{name: "b", org_id: 2}, auth: @editor, changeset: rename)
    end

    test "of an id that does not exist, or is not an id, is not found" do
      for id <- [0, "nope", nil] do
        assert {:error, %Error{reason: :not_found, location: {Files, :delete, 2, _}}} =
                 Files.delete(id, auth: :system)

        assert {:error, %Error{reason: :not_found}} = Files.update(id, %{}, auth: :system)
      end
    end

    test "maps the changeset error and keeps the changeset", %{item: file} do
      assert {:error, %Error{reason: :unprocessable_entity, details: details}} =
               Files.update(file, %{name: ""}, auth: :system)

      assert %{errors: %{name: ["can't be blank"]}, changeset: %Ecto.Changeset{}} = details
    end

    test "sends the event with the options of the auth", %{item: file} do
      :ok = Files.subscribe(%{org_id: @org}, auth: @reader)

      {:ok, _new, _old} = Files.update(file, %{name: "b"}, auth: :system)

      assert_receive %Event{
        resource: Files,
        action: :update,
        new: %File{name: "b"},
        old: %File{name: "a.txt"},
        actor: nil
      }

      {:ok, _file} = Files.delete(file, auth: @editor)
      assert_receive %Event{action: :delete, new: nil, actor: "u1"}
      Files.unsubscribe(%{org_id: @org})
    end

    test "can be replaced", %{item: file} do
      write = fn entity, attrs, opts, auth -> {:ok, {entity.id, attrs, opts, auth}} end

      assert {:ok, {id, %{name: "c"}, [], @editor}} =
               ExBuro.Resource.update(
                 Files.__resource__(),
                 file,
                 %{name: "c"},
                 [auth: @editor],
                 write
               )

      assert id == file.id
    end
  end

  test "change/2 gives the changeset of an entity, or of a new one", %{item: file} do
    assert %Ecto.Changeset{valid?: true, data: ^file} = Files.change(file, %{name: "b"})
    assert %Ecto.Changeset{valid?: false, data: %File{id: nil}} = Files.change(nil, %{})
  end
end
