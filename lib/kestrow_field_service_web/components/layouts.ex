defmodule KestrowFieldServiceWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use KestrowFieldServiceWeb, :html

  alias KestrowFieldServiceWeb.{Format, Icons}

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  The application's shell, as the design draws it: a 232 px sidebar on surface-1 with the
  person's own items (the planner's Plan, Work and Report; the warehouse's kits and stock), the
  person and the theme switch at its foot, then a 56 px top bar with the breadcrumbs and, on the
  right, the link to Sales and the time. The page's content follows.

  The way out is in the person's menu at the sidebar's foot (their access, sign out), since these
  pages draw no top bar of their own: the root layout leaves its own out where `shell` is set.
  """
  attr :flash, :map, required: true
  attr :person, :map, required: true, doc: "who is signed in: name, initials, role"
  attr :nav, :atom, default: nil, doc: "the sidebar item the page belongs to"
  attr :counts, :map, default: %{}, doc: "the sidebar's counts: inbox, crews, attention"

  attr :pulse, :atom,
    default: nil,
    doc: "the count that rose while this page was open, which glows once; the others are plain"

  attr :now, :any, default: nil, doc: "the time the top bar shows"
  attr :linked, :boolean, default: true, doc: "whether the top bar says it is linked to Sales"

  slot :crumbs, required: true
  slot :top_right
  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <div class="kfs" id="kfs">
      <div class="app">
        <aside class="side">
          <div class="brand">
            <div class="brand-mark">K</div>
            <div>
              <div class="brand-name">Kestrow &amp; Sons</div>
              <div class="brand-sub">Field service</div>
            </div>
          </div>
          <.nav person={@person} nav={@nav} counts={@counts} pulse={@pulse} />
          <div :if={@person.role == :warehouse} class="cap" style="padding: 0 10px;">
            The warehouse sees kits and stock. Orders, crews and windows belong to the planner.
          </div>
          <div class="side-foot">
            <div
              id="who-menu"
              class="who-menu pop-in"
              hidden
              phx-click-away={JS.set_attribute({"hidden", ""}, to: "#who-menu")}
              phx-window-keydown={JS.set_attribute({"hidden", ""}, to: "#who-menu")}
              phx-key="Escape"
            >
              <a href="/access">Your access</a>
              <.form for={%{}} action="/auth/ehos/sign-out" method="post" id="sign-out">
                <button type="submit">Sign out</button>
              </.form>
            </div>
            <button
              type="button"
              class="who"
              id="who"
              aria-haspopup="menu"
              phx-click={JS.toggle_attribute({"hidden", ""}, to: "#who-menu")}
            >
              <div class="avatar">{@person.initials}</div>
              <div style="min-width: 0; flex: 1;">
                <div style="font-size: 13px; font-weight: 500;">{@person.name}</div>
                <div class="cap">{role_label(@person.role)}</div>
              </div>
            </button>
            <button
              class="btn btn-ghost btn-sm btn-icon"
              type="button"
              aria-label="Switch theme"
              phx-click={JS.dispatch("phx:toggle-theme")}
            >
              <Icons.icon name={:moon} size={15} />
            </button>
          </div>
        </aside>

        <main class="main">
          <header class="top">
            <div class="crumbs">{render_slot(@crumbs)}</div>
            <div class="top-right">
              <%= if @top_right != [] do %>
                {render_slot(@top_right)}
              <% else %>
                <span :if={@linked} class="linked"><span class="dot dot-live"></span>Linked to Sales</span>
                <span :if={@now} class="num t3">{Format.now(@now)}</span>
              <% end %>
            </div>
          </header>
          {render_slot(@inner_block)}
        </main>
      </div>
      <.flash_group flash={@flash} />
    </div>
    """
  end

  @doc "A page outside the shell, such as the design system's: the content in a narrow column."
  attr :flash, :map, required: true
  slot :inner_block, required: true

  def plain(assigns) do
    ~H"""
    <main class="px-4 py-20 sm:px-6 lg:px-8">
      <div class="mx-auto max-w-2xl space-y-4">
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
    """
  end

  attr :person, :map, required: true
  attr :nav, :atom, default: nil
  attr :counts, :map, default: %{}
  attr :pulse, :atom, default: nil

  defp nav(%{person: %{role: :warehouse}} = assigns) do
    ~H"""
    <nav class="nav" aria-label="Main">
      <div class="nav-label">Warehouse</div>
      <.nav_item
        to={~p"/kitting"}
        icon={:kit}
        on={@nav == :kitting}
        count={@counts[:attention]}
        pulse={@pulse == :attention}
      >
        Kitting
      </.nav_item>
      <.nav_item to={~p"/stock"} icon={:stock} on={@nav == :stock}>Stock counts</.nav_item>
    </nav>
    """
  end

  defp nav(assigns) do
    ~H"""
    <nav class="nav" aria-label="Main">
      <div class="nav-label">Plan</div>
      <.nav_item
        to={~p"/inbox"}
        icon={:inbox}
        on={@nav == :inbox}
        count={@counts[:inbox]}
        pulse={@pulse == :inbox}
        id="nav-inbox"
      >
        Inbox
      </.nav_item>
      <.nav_item to={~p"/schedule"} icon={:schedule} on={@nav == :schedule}>Schedule</.nav_item>
      <.nav_item to={~p"/load"} icon={:load} on={@nav == :load}>Crew load</.nav_item>
      <div class="nav-label">Work</div>
      <.nav_item to={~p"/kitting"} icon={:kit} on={@nav == :kitting}>Kitting</.nav_item>
      <.nav_item
        to={~p"/crews"}
        icon={:crews}
        on={@nav == :crews}
        count={@counts[:crews]}
        id="nav-crews"
      >
        Book crews
      </.nav_item>
      <div class="nav-label">Report</div>
      <.nav_item to={~p"/operations"} icon={:operations} on={@nav == :operations}>
        Operations
      </.nav_item>
    </nav>
    """
  end

  attr :to, :string, required: true
  attr :icon, :atom, required: true
  attr :on, :boolean, default: false
  attr :count, :integer, default: nil
  attr :pulse, :boolean, default: false
  attr :id, :string, default: nil
  slot :inner_block, required: true

  # The count's id carries the count, so a count that rose is a new element and glows once; one
  # that stays keeps its element, and its class, so a page drawn again does not glow it again.
  defp nav_item(assigns) do
    ~H"""
    <.link navigate={@to} class={@on && "on"} id={@id}>
      <Icons.icon name={@icon} />{render_slot(@inner_block)}<span
        :if={@count && @count > 0}
        class={["count", @pulse && "pulse-once"]}
        id={@id && "#{@id}-count-#{@count}"}
      >{@count}</span>
    </.link>
    """
  end

  defp role_label(:planner), do: "Planner"
  defp role_label(:warehouse), do: "Warehouse"
  defp role_label(:installer), do: "Installer"
  defp role_label(:sales_coordinator), do: "Sales coordinator"
  defp role_label(_role), do: ""

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 [[data-theme-source=system]_&]:!left-0 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
