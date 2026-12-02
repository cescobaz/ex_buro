defmodule ExBuro.ApiTest do
  use ExUnit.Case, async: true

  require ExBuro.Api

  alias ExBuro.Api
  alias ExBuro.Errors.Error

  describe "map_response/2" do
    test "returns the body of a 2xx response" do
      assert Api.map_response({:ok, %Req.Response{status: 201, body: %{"id" => 1}}}) ==
               {:ok, %{"id" => 1}}
    end

    test "maps any other status to an internal error" do
      assert {:error, %Error{reason: :internal_server_error, internal: true} = error} =
               Api.map_response({:ok, %Req.Response{status: 429, body: "slow"}}, %{api: :files})

      assert %{status: 429, body: "slow", api: :files} = error.details
      assert {__MODULE__, _, _, _} = error.location
    end

    test "maps an exception to an internal error" do
      assert {:error, %Error{internal: true, details: %{exception: "timeout"}}} =
               Api.map_response({:error, %RuntimeError{message: "timeout"}})
    end
  end
end
