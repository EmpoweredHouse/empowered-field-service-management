defmodule KestrowFieldServiceWeb.SignedIn do
  @moduledoc """
  The person on a page of the application's shell. The router's `:signed_in` pipeline has sent a
  visitor to sign in before the first render; on the socket, `on_mount(:person, …)` reads the
  person again from the session (`EhOsContract.Auth.Session.actor/2`), sends one whose sign-in
  ended to sign in, and assigns who they are, the session a page asks the actor of again on each
  command, and the sidebar's counts.

  A page names who may use it with `on_mount {SignedIn, :planner}` (or `:kitting`, the planner
  and the warehouse): another person goes to their own first page, since the pages would ask
  queries their role may not. The contracts refuse them all the same.
  """
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [redirect: 2]

  alias EhOsContract.Auth.Session
  alias KestrowFieldService.People
  alias KestrowFieldService.Shell

  @doc false
  def on_mount(:person, _params, session, socket) do
    case Session.actor(session) do
      {:ok, actor} ->
        {:cont,
         socket
         |> assign(:shell, true)
         |> assign(:session, session)
         |> assign(:person, People.who(actor))
         |> assign(:counts, Shell.counts(actor))}

      {:error, _reason} ->
        {:halt, redirect(socket, to: "/auth/ehos/sign-in")}
    end
  end

  def on_mount(:planner, _params, _session, socket), do: admit(socket, [:planner])
  def on_mount(:kitting, _params, _session, socket), do: admit(socket, [:planner, :warehouse])

  @doc "The first page of a person with `role`."
  @spec home(People.role()) :: String.t()
  def home(:planner), do: "/inbox"
  def home(:warehouse), do: "/kitting"
  def home(_role), do: "/access"

  defp admit(%{assigns: %{person: %{role: role}}} = socket, roles) do
    if role in roles, do: {:cont, socket}, else: {:halt, redirect(socket, to: home(role))}
  end
end
