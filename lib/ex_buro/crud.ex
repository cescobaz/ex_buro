defmodule ExBuro.Crud do
  @moduledoc """
  What the callers of durc CRUD modules share.

  `require ExBuro.Crud` before calling `map_result/1`: it is a macro.
  """

  use Gettext, backend: ExBuro.Gettext

  alias ExBuro.Errors.Error

  @gettext {ExBuro.Gettext, "errors"}

  @doc """
  Maps the result of a durc CRUD call to the result of a context.

    * `{:ok, value}`, `{:ok, new, old}` and `{:error, %Error{}}` are returned
      as they are
    * `{:error, :not_found}` gives a `:not_found` error
    * `{:error, %Ecto.Changeset{}}` gives an `:unprocessable_entity` error,
      with the field errors in `details.errors` and the changeset in
      `details.changeset`
    * any other `{:error, reason}` gives an internal
      `:internal_server_error` error, with the reason in `details.reason`

  The location of the error is the one of the call.
  """
  defmacro map_result(result) do
    [location] = Macro.Env.stacktrace(__CALLER__)

    quote do
      ExBuro.Crud.do_map_result(unquote(result), unquote(Macro.escape(location)))
    end
  end

  @doc """
  Does what `map_result/1` does, with the given `location`.
  """
  def do_map_result({:ok, _value} = ok, _location), do: ok
  def do_map_result({:ok, _new, _old} = ok, _location), do: ok
  def do_map_result({:error, %Error{}} = error, _location), do: error

  def do_map_result({:error, :not_found}, location) do
    {:error,
     Error.new(:not_found, %{
       message: dgettext_noop("errors", "Not found"),
       gettext: @gettext,
       location: location
     })}
  end

  def do_map_result({:error, %Ecto.Changeset{} = changeset}, location) do
    {:error,
     Error.new(:unprocessable_entity, %{
       message: dgettext_noop("errors", "Invalid data"),
       gettext: @gettext,
       details: %{errors: ExBuro.Ecto.changeset_errors(changeset), changeset: changeset},
       location: location
     })}
  end

  def do_map_result({:error, reason}, location) do
    {:error,
     Error.new(:internal_server_error, %{
       details: %{reason: reason},
       internal: true,
       location: location
     })}
  end
end
