defmodule ExBuro.Resource.Auth do
  @moduledoc """
  The behaviour of the module given as `auth:` to `use ExBuro.Resource`.

  An auth is the value of the `auth:` option of a context function. Its
  shape is the one the module accepts.
  """

  @type auth :: term

  @doc """
  Takes `:auth` out of `opts`. Returns `{auth, opts}`; raises when it is
  missing or is not an auth.
  """
  @callback pop!(opts :: keyword) :: {auth, keyword}

  @doc """
  Returns the options of the event of a write made with `auth`.
  """
  @callback event(auth) :: keyword

  @doc """
  Checks that `auth` has `permission` on the scope `scope_id`. `permission`
  is `nil` for an action without one.

  Returns `:ok` or `{:error, error}`.
  """
  @callback authorize(auth, scope_id :: term, permission :: atom | nil) :: :ok | {:error, term}
end
