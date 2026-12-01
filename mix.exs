defmodule ASDF.MixProject do
  use Mix.Project

  def project do
    [
      app: :asdf,
      version: "0.1.0",
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      description: "Reader and writer for the Advanced Scientific Data Format (ASDF).",
      package: package(),
      deps: deps(),
      docs: docs(),
      test_coverage: [summary: [threshold: 0]],
      dialyzer: [plt_add_apps: [:mix, :yamerl]]
    ]
  end

  def application do
    [
      extra_applications: [:logger, :crypto]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp package do
    [
      name: "asdf",
      licenses: ["BSD-3-Clause"],
      links: %{
        "ASDF Standard" => "https://www.asdf-format.org/projects/asdf-standard/en/latest/"
      },
      files: ~w(lib priv mix.exs README.md CHANGELOG.md LICENSE)
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: ["README.md", "CHANGELOG.md", "docs/compatibility.md", "docs/spec-coverage.md"],
      source_url: nil
    ]
  end

  defp deps do
    [
      {:yamerl, "~> 0.10.0"},
      {:ex_json_schema, "~> 0.11.5"},
      {:stream_data, "~> 1.2", only: [:dev, :test]},
      {:ex_doc, "~> 0.38", only: :dev, runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev], runtime: false},
      {:benchee, "~> 1.4", only: :dev}
    ]
  end
end
