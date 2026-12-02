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
  Checks that `auth` may do `action` (`:read`, `:create`, `:update` or
  `:delete`) on `target`: the params of a read, the attrs of a create, the
  entity of an update or a delete. `opts` are the options given with the
  module to `use ExBuro.Resource`.

  Returns `:ok` or `{:error, error}`.
  """
  @callback authorize(auth, action :: atom, target :: map, opts :: keyword) ::
              :ok | {:error, term}
end
