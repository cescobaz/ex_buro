defmodule ExBuro.Errors.Error do
  @moduledoc """
  The error of an application.

    * `reason` - the category, an HTTP status atom such as `:not_found`
    * `message` - a fixed English sentence with `%{placeholders}`
    * `details` - technical data, and the values of the placeholders
    * `location` - where the error was built: `{module, function, arity, [file: _, line: _]}`
    * `stacktrace` - the call stack, when asked for
    * `internal` - `true` when the user must only see a generic error
    * `gettext` - `{backend, domain}`, where the message is translated, or
      `nil` for a message that stays in English
  """

  use Gettext, backend: ExBuro.Gettext

  defexception [
    :reason,
    :location,
    :message,
    :stacktrace,
    :gettext,
    details: %{},
    internal: false
  ]

  @doc """
  Builds an error with `reason`.

  `opts` is a map with `:message`, `:details`, `:location`, `:internal`,
  `:gettext` and `:stacktrace` (`true` stores the current call stack).
  """
  def new(reason, %{} = opts \\ %{}) when is_atom(reason) do
    %__MODULE__{
      reason: reason,
      location: Map.get(opts, :location),
      message: Map.get(opts, :message),
      details: Map.get(opts, :details, %{}),
      internal: Map.get(opts, :internal, false),
      gettext: Map.get(opts, :gettext),
      stacktrace: if(Map.get(opts, :stacktrace), do: current_stacktrace())
    }
  end

  @doc """
  Returns the sentence a user reads: the message, translated by the Gettext
  backend of the error in its current locale, with its placeholders filled
  from the details. An internal error, or one with no message, gives a
  generic sentence, translated by `ExBuro.Gettext`.
  """
  def translate(%__MODULE__{internal: false, message: message} = error)
      when is_binary(message) do
    case error.gettext do
      {backend, domain} -> Gettext.dgettext(backend, domain, message, error.details)
      nil -> format_message(error)
    end
  end

  def translate(%__MODULE__{}), do: dgettext("errors", "Something went wrong")

  @doc """
  Returns the message in English with its placeholders filled, or `nil` when
  the error has no message.
  """
  def format_message(%__MODULE__{message: nil}), do: nil

  def format_message(%__MODULE__{message: message, details: details}) do
    Regex.replace(~r"%{(\w+)}", message, fn placeholder, key ->
      case Enum.find(details, fn {k, _v} -> to_string(k) == key end) do
        {_key, value} when is_binary(value) -> value
        {_key, value} -> inspect(value)
        nil -> placeholder
      end
    end)
  end

  @doc """
  Returns the location as `"file:line Module.function/arity"`, or `nil` when
  the error has none.
  """
  def format_location(%__MODULE__{location: {module, function, arity, where}}) do
    "#{where[:file]}:#{where[:line]} #{Exception.format_mfa(module, function, arity)}"
  end

  def format_location(%__MODULE__{}), do: nil

  @impl true
  def message(%__MODULE__{} = error) do
    "#{error.reason}: #{format_message(error)} (#{format_location(error)})"
  end

  defp current_stacktrace do
    {:current_stacktrace, stacktrace} = Process.info(self(), :current_stacktrace)
    stacktrace
  end
end
