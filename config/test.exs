import Config

config :ehos_contract, EhosContract.Testing, now: {FieldService.ClockMock, :now, []}
config :field_service, FieldService.Clock, impl: FieldService.ClockMock
config :field_service, FieldService.Access, impl: FieldService.AccessMock
config :field_service, FieldServiceWeb.Health, server: false
config :ehos_contract, subscriptions: :manual, bus: {EhosContract.Bus.Local, []}

config :ehos_contract_auth,
  issuer: "https://ehos.test",
  audience: "field-service/test",
  pin_keys: true,
  people_directory: EhosContract.Auth.Testing.People

config :field_service, Oban, testing: :manual

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :field_service, FieldService.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "field_service_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2,
  port: String.to_integer(System.get_env("PGPORT", "5435"))

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :field_service, FieldServiceWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "Zy0uI5rai9eLEj8liTE87W80F4N/Y6JyQhCEf4Ijpn0q2HuFlrb5I7OGRKZKN/6O",
  server: false

# In test we don't send emails
config :field_service, FieldService.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
