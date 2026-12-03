defmodule KestrowFieldService.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  use Boundary, top_level?: true, deps: [KestrowFieldService, KestrowFieldServiceWeb]
  @impl true
  def start(_type, _args) do
    # KestrowFieldService.LogRedaction: a crashed process's report keeps out what it held.
    KestrowFieldService.LogRedaction.install()
    # eh-os D-93: a trace of each request and query, sent where EHOS says, if it says.
    OpentelemetryBandit.setup(public_endpoint: true)
    OpentelemetryPhoenix.setup(adapter: :bandit)
    OpentelemetryEcto.setup([:kestrow_field_service, :repo])

    children = [
      KestrowFieldServiceWeb.Telemetry,
      KestrowFieldService.Repo,
      {Oban, Application.fetch_env!(:kestrow_field_service, Oban)},
      KestrowFieldService.InMemoryBus,
      EhosContract,
      {EhosContract.Auth, Application.get_env(:kestrow_field_service, EhosContract.Auth, [])},
      {KestrowFieldService.SignIn,
       Application.get_env(:kestrow_field_service, EhosContract.Auth.SignIn, [])},
      {EhosContract.Auth.Development, [url: "http://localhost:4000"]},
      # Its own credential at EHOS, to read the people, where EHOS gives it one.
      workload(Application.get_env(:ehos_contract_auth, :workload)),
      KestrowFieldServiceWeb.Health,
      {DNSCluster,
       query: Application.get_env(:kestrow_field_service, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: KestrowFieldService.PubSub},
      # Start a worker by calling: KestrowFieldService.Worker.start_link(arg)
      # {KestrowFieldService.Worker, arg},
      # Start to serve requests, typically the last entry
      KestrowFieldServiceWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: KestrowFieldService.Supervisor]
    Supervisor.start_link(Enum.reject(children, &is_nil/1), opts)
  end

  # Without it, development and tests read the people `people_directory` names instead.
  defp workload(nil), do: nil
  defp workload(_configured), do: EhosContract.Auth.Workload

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    KestrowFieldServiceWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
