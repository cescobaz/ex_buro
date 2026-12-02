defmodule ExBuro.Ecto do
  @moduledoc """
  Functions on Ecto data.
  """

  @doc """
  Returns the errors of `changeset` as a map of field to list of English
  messages, with the placeholders filled.
  """
  def changeset_errors(%Ecto.Changeset{} = changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
