defmodule KestrowFieldServiceWeb.CertificateLineTest do
  @moduledoc """
  The crew page's certificate line: which labels it draws, and where, so that none meets another.
  The widths themselves are the browser's (`.cert-fit`, `.cert-ends` in kfs.css).
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias KestrowFieldServiceWeb.CrewComponents

  test "a week between: the weeks fill the room between the end and the job, and stop before it" do
    html = line(~D[2026-12-04], ~D[2026-12-14], ~D[2026-12-16])

    assert text(html, "[data-gap] .fit-long") == "1 week without a valid certificate"
    assert text(html, "[data-gap] .fit-short") == "1 week"
    assert attr(html, "[data-gap]", "class") =~ "cert-fit-34"
    assert attr(html, "[data-gap]", "style") =~ "right: calc(100% - var(--j) + 8px)"
    assert text(html, "[data-job]") == "this job"
    assert text(html, ".cert-ends [data-ends]") == "ends Fri 4 Dec"
    assert text(html, "[data-range]") == "14–16 Dec"
  end

  test "a day between: no weeks to say, and the end's day may go left of its mark" do
    html = line(~D[2026-12-13], ~D[2026-12-14], ~D[2026-12-16])

    assert query(html, "[data-gap]") == []
    assert text(html, ".cert-ends [data-ends]") == "ends Sun 13 Dec"
    assert text(html, "[data-job]") == "this job"
  end

  test "ending once the job has begun: the job's days go up beside it, the end's day alone below" do
    html = line(~D[2026-12-15], ~D[2026-12-14], ~D[2026-12-16])

    assert query(html, "[data-gap]") == []
    assert query(html, "[data-range]") == []
    assert query(html, ".cert-ends") == []
    assert text(html, "[data-job]") == "this job · 14–16 Dec"
    assert text(html, "[data-ends]") == "ends Tue 15 Dec"
  end

  test "a hundred weeks between still fall back to the short words" do
    html = line(~D[2024-12-13], ~D[2026-11-16], ~D[2026-11-18])

    assert text(html, "[data-gap] .fit-long") == "100 weeks without a valid certificate"
    assert attr(html, "[data-gap]", "class") =~ "cert-fit-37"
    # The job sits at the line's far end: its labels end at the line's edge, not past it.
    assert attr(html, "[data-job]", "style") =~ "calc(100% - 48px)"
    assert attr(html, "[data-range]", "style") =~ "calc(100% - 54px)"
  end

  test "a job long before the end still starts on the line" do
    html = line(~D[2026-12-15], ~D[2026-12-01], ~D[2026-12-16])

    assert attr(html, "[role=img]", "style") =~ "--j: 12.0%;"
  end

  defp line(ends, from, to) do
    render_component(&CrewComponents.certificate_line/1,
      installer: %{
        installer_id: "priya",
        valid_until: ends,
        qualifications: [%{code: :fire_door_installer, valid_until: ends}]
      },
      view: %{
        window_from: from,
        window_to: to,
        order: %{required_qualifications: [:fire_door_installer]}
      }
    )
  end

  defp query(html, selector),
    do: html |> LazyHTML.from_fragment() |> LazyHTML.query(selector) |> Enum.to_list()

  defp text(html, selector) do
    [node] = query(html, selector)
    node |> LazyHTML.text() |> String.trim()
  end

  defp attr(html, selector, name) do
    [node] = query(html, selector)
    node |> LazyHTML.attribute(name) |> List.first()
  end
end
