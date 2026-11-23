defmodule KestrowFieldServiceWeb.Router do
  use KestrowFieldServiceWeb, :router

  pipeline :commands do
    plug :accepts, ["json"]
    plug EhOsContract.Auth.Plug
  end

  pipeline :signed_in do
    plug EhOsContract.Auth.Session
  end

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {KestrowFieldServiceWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/access", KestrowFieldServiceWeb do
    pipe_through [:browser, :signed_in]

    get "/", AccessController, :show
  end

  scope "/entries", KestrowFieldServiceWeb do
    pipe_through [:browser, :signed_in]

    live "/new", EntryLive
  end

  scope "/api" do
    pipe_through :commands

    forward "/", EhOsContract.Plug, contracts: [KestrowFieldService.Contracts.Entries]
  end

  scope "/auth" do
    pipe_through :browser

    forward "/ehos", EhOsContract.Auth.SignIn.Router
  end

  scope "/", KestrowFieldServiceWeb do
    pipe_through :browser

    get "/", PageController, :home
    live "/design-system", DesignSystemLive
  end

  # Other scopes may use custom stacks.
  # scope "/api", KestrowFieldServiceWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:kestrow_field_service, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: KestrowFieldServiceWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end

    forward "/dev", EhOsContract.Auth.Development.Router
  end
end
