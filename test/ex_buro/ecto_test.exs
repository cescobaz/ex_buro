defmodule ExBuro.EctoTest do
  use ExUnit.Case, async: true

  test "changeset_errors/1 fills the placeholders" do
    changeset =
      {%{}, %{name: :string}}
      |> Ecto.Changeset.cast(%{name: "ab"}, [:name])
      |> Ecto.Changeset.validate_length(:name, min: 3)

    assert ExBuro.Ecto.changeset_errors(changeset) ==
             %{name: ["should be at least 3 character(s)"]}
  end
end
