defmodule FieldServiceWeb.DateFieldTest do
  @moduledoc """
  A day is chosen in `FieldComponents.date_field/1` alone: its transparent date input opens the browser's
  calendar only through the hook, so a date input drawn another way cannot be clicked.
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias FieldServiceWeb.FieldComponents

  test "the field writes the day in words over a date input that carries the calendar's hook" do
    html =
      render_component(&FieldComponents.date_field/1,
        label: "From",
        name: "window[window_from]",
        value: ~D[2026-12-04],
        id: "window-from"
      )

    [input] =
      html |> LazyHTML.from_fragment() |> LazyHTML.query(~s|input[type="date"]|) |> Enum.to_list()

    assert attribute(input, "id") == "window-from"
    assert attribute(input, "value") == "2026-12-04"
    assert attribute(input, "phx-hook") =~ "DatePicker"
    assert html =~ "Fri 4 Dec 2026"
  end

  test "a day given as text is the same day, and no day leaves the words empty" do
    from_text =
      render_component(&FieldComponents.date_field/1,
        label: "To",
        name: "to",
        value: "2026-12-04",
        id: "to"
      )

    none =
      render_component(&FieldComponents.date_field/1,
        label: "To",
        name: "to",
        value: nil,
        id: "to"
      )

    assert from_text =~ "Fri 4 Dec 2026"
    refute none =~ "2026"
  end

  test "no page draws a date input of its own" do
    own =
      for path <- Path.wildcard("lib/**/*.{ex,heex}"),
          path != "lib/field_service_web/components/field_components.ex",
          File.read!(path) =~ ~s|type="date"|,
          do: path

    assert own == [],
           "Draw these days with FieldComponents.date_field/1, whose hook opens the calendar: #{inspect(own)}"
  end

  defp attribute(node, name), do: node |> LazyHTML.attribute(name) |> List.first()
end
