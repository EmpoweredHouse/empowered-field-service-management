defmodule FieldService.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  use Boundary, top_level?: true, deps: [FieldService, FieldServiceWeb]
  @impl true
  def start(_type, _args) do
    # FieldService.LogRedaction: a crashed process's report keeps out what it held.
    FieldService.LogRedaction.install()
    # eh-os D-93: a trace of each request and query, sent where EHOS says, if it says.
    OpentelemetryBandit.setup(public_endpoint: true)
    OpentelemetryPhoenix.setup(adapter: :bandit)
    OpentelemetryEcto.setup([:field_service, :repo])

    children = [
      FieldServiceWeb.Telemetry,
      FieldService.Repo,
      {Oban, Application.fetch_env!(:field_service, Oban)},
      FieldService.InMemoryBus,
      EhosContract,
      {EhosContract.Auth, Application.get_env(:field_service, EhosContract.Auth, [])},
      {FieldService.SignIn, Application.get_env(:field_service, EhosContract.Auth.SignIn, [])},
      {EhosContract.Auth.Development,
       Application.get_env(:field_service, EhosContract.Auth.Development, [])},
      # Its own credential at EHOS, to read the people, where EHOS gives it one.
      workload(Application.get_env(:ehos_contract_auth, :workload)),
      FieldServiceWeb.Health,
      {DNSCluster, query: Application.get_env(:field_service, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: FieldService.PubSub},
      # Start a worker by calling: FieldService.Worker.start_link(arg)
      # {FieldService.Worker, arg},
      # Start to serve requests, typically the last entry
      FieldServiceWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: FieldService.Supervisor]
    Supervisor.start_link(Enum.reject(children, &is_nil/1), opts)
  end

  # Without it, development and tests read the people `people_directory` names instead.
  defp workload(nil), do: nil
  defp workload(_configured), do: EhosContract.Auth.Workload

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    FieldServiceWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
