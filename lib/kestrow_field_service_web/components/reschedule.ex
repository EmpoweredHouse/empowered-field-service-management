defmodule KestrowFieldServiceWeb.Reschedule do
  @moduledoc """
  The form that moves a confirmed window: from, to and why, in a popover under the button that
  opened it. The order detail and the order's timeline both open it; the page sends
  `reschedule_window` through `KestrowFieldService.OrderView.reschedule/4`.
  """
  use Phoenix.Component

  alias KestrowFieldServiceWeb.{Format, Icons, Orders}

  @reasons [
    {"site_not_ready", "Site not ready"},
    {"customer_request", "The customer's request"},
    {"crew_unavailable", "Crew unavailable"},
    {"parts_late", "Parts late"}
  ]

  attr :params, :map, required: true, doc: "the form's values: window_from, window_to, reason"
  attr :refusal, :string, default: nil
  attr :style, :string, default: "right: 0; top: calc(100% + 8px);"

  def popover(assigns) do
    assigns = assign(assigns, :reasons, @reasons)

    ~H"""
    <.form
      for={%{}}
      as={:window}
      id="reschedule"
      phx-change="reschedule_change"
      phx-submit="reschedule"
      class="pop pop-in"
      style={"#{@style} width: 340px; display: flex; flex-direction: column; gap: 12px; text-align: left;"}
    >
      <div style="display: flex; gap: 10px;">
        <label class="field" style="flex: 1;">
          From<span class="input date-input" style="width: 100%;"><Icons.icon
            name={:calendar}
            size={14}
          /><span>{text(@params["window_from"])}</span><input
            type="date"
            name="window[window_from]"
            value={@params["window_from"]}
            aria-label="From"
          /></span>
        </label>
        <label class="field" style="flex: 1;">
          To<span class="input date-input" style="width: 100%;"><Icons.icon
            name={:calendar}
            size={14}
          /><span>{text(@params["window_to"])}</span><input
            type="date"
            name="window[window_to]"
            value={@params["window_to"]}
            aria-label="To"
          /></span>
        </label>
      </div>
      <label class="field">
        Why
        <select name="window[reason]" class="input" style="width: 100%;">
          <option
            :for={{value, label} <- @reasons}
            value={value}
            selected={@params["reason"] == value}
          >
            {label}
          </option>
        </select>
      </label>
      <p :if={Orders.off_day(@params)} class="err" id="reschedule-off-day">
        {Orders.off_day(@params)}
      </p>
      <p :if={@refusal} class="err" id="reschedule-refusal">{@refusal}</p>
      <div style="display: flex; gap: 8px;">
        <button
          type="submit"
          class="btn btn-primary btn-sm"
          id="reschedule-send"
          disabled={Orders.off_day(@params) != nil}
        >
          Reschedule
        </button>
        <button type="button" class="btn btn-ghost btn-sm" phx-click="reschedule_cancel">Cancel</button>
      </div>
    </.form>
    """
  end

  @doc "The form's first values: the window as it stands, and `reason`."
  @spec params(map(), String.t()) :: map()
  def params(order, reason) do
    %{
      "window_from" => order.confirmed_from && Date.to_iso8601(order.confirmed_from),
      "window_to" => order.confirmed_to && Date.to_iso8601(order.confirmed_to),
      "reason" => reason
    }
  end

  @doc "A refusal of `reschedule_window`, in one sentence."
  @spec refusal(term()) :: String.t()
  def refusal(%EhOsContract.Rejection{invariant: :only_a_confirmed_window_changes}),
    do: "Only a confirmed window is rescheduled: answer the order first."

  def refusal(%EhOsContract.Rejection{invariant: :window_at_most_two_weeks}),
    do: "A window is at most two weeks: choose fewer days."

  def refusal(%EhOsContract.Rejection{invariant: :window_in_order}),
    do: "The window ends before it starts: choose the days again."

  def refusal(%EhOsContract.Rejection{invariant: invariant}),
    do: "Refused: #{invariant |> Phoenix.Naming.humanize() |> String.downcase()}."

  def refusal({:invalid, _fields}), do: "Choose both days and the reason."
  def refusal(:missing_capability), do: "Only a planner reschedules a window."
  def refusal(_reason), do: "The window could not be moved just now. Try again."

  defp text(nil), do: ""
  defp text(""), do: ""

  defp text(iso) do
    case Date.from_iso8601(iso) do
      {:ok, date} -> Format.day_year(date)
      _error -> iso
    end
  end
end
