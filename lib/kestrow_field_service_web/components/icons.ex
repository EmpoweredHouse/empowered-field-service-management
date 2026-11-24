defmodule KestrowFieldServiceWeb.Icons do
  @moduledoc """
  The line icons the design draws with (24 px grid, 1.5 px stroke, mitred joins), each by name.
  """
  use Phoenix.Component

  attr :name, :atom, required: true
  attr :size, :integer, default: 16
  attr :stroke, :any, default: "1.5"
  attr :rest, :global

  def icon(assigns) do
    ~H"""
    <svg
      width={@size}
      height={@size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width={@stroke}
      stroke-linejoin="miter"
      aria-hidden="true"
      {@rest}
    >
      {path(%{name: @name})}
    </svg>
    """
  end

  defp path(%{name: :inbox} = assigns) do
    ~H"""
    <polyline points="22 12 16 12 14 15 10 15 8 12 2 12"></polyline><path d="M5.45 5.11 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11z">
    </path>
    """
  end

  defp path(%{name: :back} = assigns), do: ~H|<polyline points="15 18 9 12 15 6"></polyline>|

  defp path(%{name: :forward} = assigns), do: ~H|<polyline points="9 18 15 12 9 6"></polyline>|

  defp path(%{name: :schedule} = assigns) do
    ~H"""
    <path d="M3 3v18h18"></path><path d="M7 7h8"></path><path d="M10 12h8"></path><path d="M8 17h5">
    </path>
    """
  end

  defp path(%{name: :load} = assigns) do
    ~H"""
    <rect x="3" y="3" width="7" height="7"></rect><rect x="14" y="3" width="7" height="7"></rect><rect
      x="3"
      y="14"
      width="7"
      height="7"
    >
    </rect><rect x="14" y="14" width="7" height="7"></rect>
    """
  end

  defp path(%{name: :kit} = assigns) do
    ~H"""
    <path d="m7.5 4.27 9 5.15"></path><path d="M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16Z">
    </path><path d="m3.3 7 8.7 5 8.7-5"></path><path d="M12 22V12"></path>
    """
  end

  defp path(%{name: :crews} = assigns) do
    ~H"""
    <path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"></path><circle cx="9" cy="7" r="4"></circle><path d="M22 21v-2a4 4 0 0 0-3-3.87">
    </path><path d="M16 3.13a4 4 0 0 1 0 7.75"></path>
    """
  end

  defp path(%{name: :operations} = assigns) do
    ~H"""
    <path d="M3 3v18h18"></path><path d="M18 17V9"></path><path d="M13 17V5"></path><path d="M8 17v-3">
    </path>
    """
  end

  defp path(%{name: :stock} = assigns) do
    ~H"""
    <path d="M3 3h18v4H3z"></path><path d="M5 7v14h14V7"></path><path d="M10 11h4"></path>
    """
  end

  defp path(%{name: :moon} = assigns) do
    ~H"""
    <path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z"></path>
    """
  end

  defp path(%{name: :pin} = assigns) do
    ~H"""
    <path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"></path><circle cx="12" cy="10" r="3">
    </circle>
    """
  end

  defp path(%{name: :info} = assigns) do
    ~H"""
    <circle cx="12" cy="12" r="10"></circle><path d="M12 16v-4"></path><path d="M12 8h.01"></path>
    """
  end

  defp path(%{name: :alert} = assigns) do
    ~H"""
    <circle cx="12" cy="12" r="10"></circle><path d="M12 7v6"></path><path d="M12 16.5v.5"></path>
    """
  end

  defp path(%{name: :calendar} = assigns) do
    ~H"""
    <rect x="3" y="4" width="18" height="18" rx="2"></rect><path d="M16 2v4"></path><path d="M8 2v4">
    </path><path d="M3 10h18"></path>
    """
  end

  defp path(%{name: :arrow_right} = assigns) do
    ~H"""
    <path d="M5 12h14"></path><path d="m12 5 7 7-7 7"></path>
    """
  end

  defp path(%{name: :check} = assigns) do
    ~H"""
    <polyline points="20 6 9 17 4 12"></polyline>
    """
  end

  defp path(%{name: :x} = assigns) do
    ~H"""
    <path d="M18 6 6 18"></path><path d="m6 6 12 12"></path>
    """
  end
end
