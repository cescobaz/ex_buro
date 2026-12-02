defmodule ExBuro.Gettext do
  @moduledoc """
  The Gettext backend of the messages of this library, in the `errors`
  domain. English is the source language.
  """

  use Gettext.Backend, otp_app: :ex_buro
end
