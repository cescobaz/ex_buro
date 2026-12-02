defmodule ExBuro.CrudTest do
  use ExUnit.Case, async: true

  require ExBuro.Crud

  alias ExBuro.Crud
  alias ExBuro.Errors.Error

  defp changeset do
    {%{}, %{name: :string}}
    |> Ecto.Changeset.cast(%{}, [:name])
    |> Ecto.Changeset.validate_required([:name])
  end

  describe "map_result/1" do
    test "returns a success and an Error as they are" do
      error = {:error, Error.new(:forbidden)}

      assert Crud.map_result({:ok, 1}) == {:ok, 1}
      assert Crud.map_result({:ok, 2, 1}) == {:ok, 2, 1}
      assert Crud.map_result(error) == error
    end

    test "maps :not_found" do
      assert {:error,
              %Error{reason: :not_found, internal: false, location: {__MODULE__, _, _, _}}} =
               Crud.map_result({:error, :not_found})
    end

    test "maps a changeset, keeping it" do
      changeset = changeset()

      assert {:error, %Error{reason: :unprocessable_entity, details: details}} =
               Crud.map_result({:error, changeset})

      assert details == %{errors: %{name: ["can't be blank"]}, changeset: changeset}
    end

    test "maps any other reason to an internal error" do
      assert {:error,
              %Error{
                reason: :internal_server_error,
                internal: true,
                details: %{reason: :too_many_results}
              }} = Crud.map_result({:error, :too_many_results})
    end
  end
end
