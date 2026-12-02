if Code.ensure_loaded?(Req) do
  defmodule ExBuro.Api do
    @moduledoc """
    What the clients of external APIs share.

    `require ExBuro.Api` before calling `map_response/2`: it is a macro.
    """

    alias ExBuro.Errors.Error

    @doc """
    Maps the result of a `Req` request to the result of an API function.

    A response with a 2xx status gives `{:ok, body}`. Anything else gives an
    internal `:internal_server_error` error, with the location of the call
    and, in its details, `details` merged over the status, the headers and
    the body of the response, or over the message of the exception. The
    details never hold the URL of the request.
    """
    defmacro map_response(result, details \\ quote(do: %{})) do
      [location] = Macro.Env.stacktrace(__CALLER__)

      quote do
        ExBuro.Api.do_map_response(
          unquote(result),
          unquote(details),
          unquote(Macro.escape(location))
        )
      end
    end

    @doc false
    def do_map_response(result, details, location) do
      case result do
        {:ok, %Req.Response{status: status, body: body}} when status in 200..299 ->
          {:ok, body}

        {:ok, %Req.Response{status: status, headers: headers, body: body}} ->
          error(Map.merge(%{status: status, headers: headers, body: body}, details), location)

        {:error, exception} ->
          error(Map.merge(%{exception: Exception.message(exception)}, details), location)
      end
    end

    defp error(details, location) do
      {:error,
       Error.new(:internal_server_error, %{
         message: "External API request failed",
         details: details,
         internal: true,
         location: location
       })}
    end
  end
end
