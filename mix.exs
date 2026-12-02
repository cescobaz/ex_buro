defmodule ExBuro.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/cescobaz/ex_buro"

  def project do
    [
      app: :ex_buro,
      version: @version,
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps(),
      gettext: [write_reference_line_numbers: false],
      name: "ExBuro",
      description: "Errors, events and resources on top of durc.",
      package: package(),
      docs: docs()
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp deps do
    [
      {:durc, github: "cescobaz/durc", ref: "b5e4f35"},
      {:ecto, "~> 3.10"},
      {:gettext, "~> 1.0"},
      {:phoenix_pubsub, "~> 2.1", optional: true},
      {:req, "~> 0.5", optional: true},
      {:ecto_sqlite3, "~> 0.26", only: :test},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => @source_url},
      files: ~w(lib priv .formatter.exs mix.exs README.md CHANGELOG.md LICENSE)
    ]
  end

  defp docs do
    [
      main: "readme",
      source_url: @source_url,
      source_ref: "v#{@version}",
      extras: ["README.md", "CHANGELOG.md", "LICENSE"]
    ]
  end
end
