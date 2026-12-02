defmodule ExBuro.ErrorsTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  require ExBuro.Test.Errors
  require ExBuro.Test.PlainErrors

  alias ExBuro.Errors.Error
  alias ExBuro.Test.{Errors, PlainErrors}

  describe "new/2" do
    test "builds an error with the location of the call" do
      error = Errors.new(:not_found, %{message: "Bot %{id} not found", details: %{id: 7}})

      assert %Error{reason: :not_found, internal: false, stacktrace: nil} = error
      assert {__MODULE__, _function, 1, where} = error.location
      assert to_string(where[:file]) =~ "test/ex_buro/errors_test.exs"
      assert where[:line] == __ENV__.line - 5
    end

    test "takes a reason alone, and options that are not a literal" do
      opts = %{message: "Something", internal: true, stacktrace: true}

      assert %Error{reason: :forbidden, message: nil, details: %{}} = Errors.new(:forbidden)

      assert %Error{internal: true, stacktrace: [_ | _], location: {_, _, _, _}} =
               Errors.new(:conflict, opts)
    end

    test "works without a Gettext backend" do
      assert %Error{message: "Gone", location: {__MODULE__, _, _, _}} =
               PlainErrors.new(:gone, %{message: "Gone"})
    end
  end

  describe "log/2" do
    test "logs every field and returns the error" do
      error = Errors.new(:not_found, %{message: "Bot %{id} not found", details: %{id: 7}})

      log = capture_log(fn -> assert Errors.log(error) == error end)

      assert log =~ "[error]"
      assert log =~ "Bot 7 not found"
      assert log =~ "test/ex_buro/errors_test.exs"
      assert capture_log(fn -> Errors.log(error, :warning) end) =~ "[warning]"
    end
  end

  describe "translate/1" do
    test "fills the placeholders, with and without a backend" do
      details = %{message: "Bot %{id} not found", details: %{id: 7}}

      assert Errors.translate(Errors.new(:not_found, details)) == "Bot 7 not found"
      assert PlainErrors.translate(PlainErrors.new(:not_found, details)) == "Bot 7 not found"
    end

    test "hides an internal error, and one with no message" do
      error = Errors.new(:internal_server_error, %{message: "It is down", internal: true})

      assert Errors.translate(error) == "Something went wrong"
      assert PlainErrors.translate(error) == "Something went wrong"
      assert Errors.translate(Errors.new(:forbidden)) == "Something went wrong"
    end

    test "translates the messages of the library in the locale of the backend" do
      {:error, not_found} = ExBuro.Crud.do_map_result({:error, :not_found}, nil)

      assert Errors.translate(not_found) == "Not found"

      Gettext.with_locale(ExBuro.Test.Gettext, "it", fn ->
        assert Errors.translate(not_found) == "Non trovato"
        assert Errors.translate(Errors.new(:forbidden)) == "Qualcosa è andato storto"
        assert PlainErrors.translate(not_found) == "Not found"
      end)
    end
  end

  test "an error can be raised" do
    assert_raise Error, ~r/not_found: Bot 7 not found/, fn ->
      raise Errors.new(:not_found, %{message: "Bot %{id} not found", details: %{id: 7}})
    end
  end
end
