import Config

# EHOS names the environment it seeds; `mix ecto.setup` seeds the one on this machine.
config :kestrow_field_service, KestrowFieldService.Seed,
  profile: System.get_env("EHOS_SEED_PROFILE"),
  environment: System.get_env("EHOS_ENVIRONMENT", if(config_env() == :dev, do: "development"))

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/kestrow_field_service start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :kestrow_field_service, KestrowFieldServiceWeb.Endpoint, server: true
end

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :kestrow_field_service, KestrowFieldServiceWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$"E,
        # Gettext translations
        ~r"priv/gettext/.*\.po$"E,
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/kestrow_field_service_web/router\.ex$"E,
        ~r"lib/kestrow_field_service_web/(controllers|live|components)/.*\.(ex|heex)$"E
      ]
    ]
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  config :kestrow_field_service, KestrowFieldService.Repo,
    # ssl: true,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  config :kestrow_field_service, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :kestrow_field_service, KestrowFieldServiceWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://bandit.hexdocs.pm/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # What EHOS gives the application at start, and nothing else, under these names
  # (https://github.com/empoweredhouse/eh-os/blob/main/docs/adr/0056-what-a-workload-is-given-at-start.md).
  # The ports are not among them: the application listens on those its `ehos.yaml` declares.

  # Who issues the credentials this application accepts, and for which audience,
  # `<application>/<environment>`.
  config :ehos_contract_auth,
    issuer: System.fetch_env!("EHOS_ISSUER"),
    audience: System.fetch_env!("EHOS_AUDIENCE")

  # The application's own credential at EHOS, which it reads the company's people with
  # (`needs.people` in `ehos.yaml`): EHOS gives the client and its key to a workload that reads
  # them, whether or not it signs people in.
  if ehos_client_id = System.get_env("EHOS_CLIENT_ID") do
    config :ehos_contract_auth,
      workload: [
        client_id: ehos_client_id,
        client_key_file: System.fetch_env!("EHOS_CLIENT_KEY_FILE")
      ]
  end

  # Set when EHOS's address is certified by the installation's own authority.
  if ehos_ca_file = System.get_env("EHOS_CA_FILE") do
    config :kestrow_field_service, EhosContract.Auth, cacertfile: ehos_ca_file
  end

  # A schema of the application's own, reached by a role that may read and write in it but not
  # change it: the migrations run before the application starts, as the schema's owner. Every
  # connection works in that schema, and so does Oban, which otherwise names `public`.
  database_schema = System.get_env("DATABASE_SCHEMA", "public")

  config :kestrow_field_service, KestrowFieldService.Repo,
    parameters: [search_path: database_schema],
    # Postgrex checks the server's certificate and name by default; this names the authority.
    ssl:
      if(ca_file = System.get_env("DATABASE_CA_CERT_FILE"),
        do: [cacertfile: ca_file],
        else: false
      )

  config :kestrow_field_service, Oban, prefix: database_schema
  # Signing people in to the pages through EHOS, which gives these when `ehos.yaml` declares
  # `sign_in` (https://github.com/empoweredhouse/eh-os/blob/main/docs/adr/0068-a-workload-that-serves-pages-is-given-a-jwk-and-the-other-applications-addresses-and-signs-out-to-its-root.md):
  # the client EHOS made for this workload and its key, the application's own address, and the
  # other applications the pages call as the person, by name, and how long a session lasts from
  # the sign-in at EHOS, the installation's (eh-os D-113). The client and its key alone are no
  # sign-in: EHOS gives them as well to a workload that reads the people (eh-os D-81) or sends mail
  # (eh-os D-140). `EHOS_SIGN_IN_APPLICATIONS` it gives only with `sign_in`, so without it the
  # application starts signing nobody in.
  if ehos_sign_in_applications = System.get_env("EHOS_SIGN_IN_APPLICATIONS") do
    config :ehos_contract_auth,
      sign_in: [
        client_id: System.fetch_env!("EHOS_CLIENT_ID"),
        client_key_file: System.fetch_env!("EHOS_CLIENT_KEY_FILE"),
        address: "https://" <> System.fetch_env!("PHX_HOST"),
        secret_key_base: System.fetch_env!("SECRET_KEY_BASE"),
        applications: Jason.decode!(ehos_sign_in_applications),
        absolute_limit: String.to_integer(System.get_env("EHOS_SIGN_IN_ABSOLUTE", "43200"))
      ]

    if ehos_ca_file = System.get_env("EHOS_CA_FILE") do
      config :kestrow_field_service, EhosContract.Auth.SignIn, cacertfile: ehos_ca_file
    end
  end

  # Where to send the application's traces, which EHOS gives when its collector takes them (eh-os
  # D-93). Without it they go nowhere, as `config/config.exs` sets, and the operator's
  # `OTEL_TRACES_EXPORTER=none`, for an installation that keeps no traces, wins over this.
  if System.get_env("OTEL_EXPORTER_OTLP_ENDPOINT") do
    config :opentelemetry, traces_exporter: :otlp
  end

  # Where the application publishes and takes integration events: its bus proxy, which EHOS gives
  # when the application publishes or subscribes (eh-os D-206). Without it there is no bus, and a
  # relay waits at its position.
  if bus_url = System.get_env("EHOS_BUS_URL") do
    config :ehos_contract, bus: {EhosBus, url: bus_url}
  end

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :kestrow_field_service, KestrowFieldServiceWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :kestrow_field_service, KestrowFieldServiceWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # ## Configuring the mailer
  #
  # In production you need to configure the mailer to use a different adapter.
  # Here is an example configuration for Mailgun:
  #
  #     config :kestrow_field_service, KestrowFieldService.Mailer,
  #       adapter: Swoosh.Adapters.Mailgun,
  #       api_key: System.get_env("MAILGUN_API_KEY"),
  #       domain: System.get_env("MAILGUN_DOMAIN")
  #
  # Most non-SMTP adapters require an API client. Swoosh supports Req, Hackney,
  # and Finch out-of-the-box. This configuration is typically done at
  # compile-time in your config/prod.exs:
  #
  #     config :swoosh, :api_client, Swoosh.ApiClient.Req
  #
  # See https://swoosh.hexdocs.pm/Swoosh.html#module-installation for details.
end
