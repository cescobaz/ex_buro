defmodule ExBuro.Errors do
  @moduledoc """
  Builds, translates and logs `ExBuro.Errors.Error`.

      defmodule MyApp.Errors do
        use ExBuro.Errors, gettext: MyApp.Gettext
      end

  It defines in the module:

    * `new/2` - a macro: `require MyApp.Errors` before calling it. It builds
      an error with `reason` and the location of the call. `opts` is the map
      of `ExBuro.Errors.Error.new/2`.

          Errors.new(:not_found, %{message: "Bot %{id} not found", details: %{id: id}})

    * `translate/1` - `ExBuro.Errors.Error.translate/3` with the backend and
      the domain of the module.
    * `log/2` - `log/2` of this module.

  ## Options

    * `:gettext` - the Gettext backend of the messages. A `:message` written
      as a string literal in `new/2`, and every message of `messages/0`, is
      added to the domain when `mix gettext.extract` runs. Without it, the
      messages stay in English.
    * `:domain` - the Gettext domain. Defaults to `"errors"`.
  """

  require Logger

  alias ExBuro.Errors.Error

  @messages ["Something went wrong", "Not found", "Invalid data"]

  @doc """
  Returns the messages of the errors built by this library that a user can
  read.
  """
  def messages, do: @messages

  defmacro __using__(opts) do
    backend = opts[:gettext]
    domain = Keyword.get(opts, :domain, "errors")

    quote do
      unquote(
        if backend do
          for message <- @messages do
            quote do
              require Gettext.Macros

              Gettext.Macros.dgettext_noop_with_backend(
                unquote(backend),
                unquote(domain),
                unquote(message)
              )
            end
          end
        end
      )

      @doc """
      Builds an `ExBuro.Errors.Error` with `reason` and the location of the
      call. `opts` is the map of `ExBuro.Errors.Error.new/2`.
      """
      defmacro new(reason, opts \\ quote(do: %{})) do
        ExBuro.Errors.__new__(reason, opts, __CALLER__, unquote(backend), unquote(domain))
      end

      @doc """
      Returns the sentence a user reads for `error`.
      """
      def translate(error),
        do: ExBuro.Errors.Error.translate(error, unquote(backend), unquote(domain))

      @doc """
      Logs every field of `error` at `level` and returns the error.
      """
      def log(error, level \\ :error), do: ExBuro.Errors.log(error, level)
    end
  end

  @doc false
  def __new__(reason, opts, caller, backend, domain) do
    [location] = Macro.Env.stacktrace(caller)

    quote do
      ExBuro.Errors.Error.new(
        unquote(reason),
        Map.put(
          unquote(extract_message(opts, backend, domain)),
          :location,
          unquote(Macro.escape(location))
        )
      )
    end
  end

  defp extract_message({:%{}, meta, pairs}, backend, domain)
       when is_list(pairs) and backend != nil do
    {:%{}, meta,
     Enum.map(pairs, fn
       {:message, message} when is_binary(message) ->
         {:message,
          quote do
            require Gettext.Macros

            Gettext.Macros.dgettext_noop_with_backend(
              unquote(backend),
              unquote(domain),
              unquote(message)
            )
          end}

       pair ->
         pair
     end)}
  end

  defp extract_message(opts, _backend, _domain), do: opts

  @doc """
  Logs every field of `error` at `level` and returns the error.
  """
  def log(%Error{} = error, level \\ :error) do
    Logger.log(level,
      error: error.reason,
      message: Error.format_message(error),
      location: Error.format_location(error),
      details: error.details,
      stacktrace: error.stacktrace && Exception.format_stacktrace(error.stacktrace)
    )

    error
  end
end
