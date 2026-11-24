# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

# Europe/London is the business's time zone (KestrowFieldService.Clock).
config :elixir, :time_zone_database, Tz.TimeZoneDatabase

config :kestrow_field_service, KestrowFieldService.Clock, impl: KestrowFieldService.ClockImpl
config :kestrow_field_service, KestrowFieldService.Seed, production_environments: ["production"]
config :kestrow_field_service, KestrowFieldService.Access, impl: KestrowFieldService.AccessImpl
config :logger, translator_inspect_opts: [limit: 0, printable_limit: 0]
config :opentelemetry, traces_exporter: :none
config :kestrow_field_service, KestrowFieldServiceWeb.Health, port: 4001

config :eh_os_contract,
  applications: [:kestrow_field_service],
  repo: KestrowFieldService.Repo,
  authorizer: EhOsContract.Auth

config :kestrow_field_service, Oban,
  engine: Oban.Engines.Basic,
  notifier: Oban.Notifiers.Postgres,
  queues: [default: 10, events: 10],
  lifeline: [rescue_after: {2, :hours}],
  pruner: [max_age: {1, :day}],
  repo: KestrowFieldService.Repo

config :kestrow_field_service,
  ecto_repos: [KestrowFieldService.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :kestrow_field_service, KestrowFieldServiceWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: KestrowFieldServiceWeb.ErrorHTML, json: KestrowFieldServiceWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: KestrowFieldService.PubSub,
  live_view: [signing_salt: "D4JDgo/W"],
  http: [port: 4000, http_2_options: [enabled: false]]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :kestrow_field_service, KestrowFieldService.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  kestrow_field_service: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.0",
  kestrow_field_service: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
