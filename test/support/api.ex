defmodule KestrowFieldServiceWeb.Api do
  @moduledoc """
  Calls of `/api` as a client makes them, with a credential the test signs
  (`EhOsContract.Auth.Testing.credential/2`), for the tests of the contracts' entry points.
  """

  import Phoenix.ConnTest
  import Plug.Conn

  @endpoint KestrowFieldServiceWeb.Endpoint

  @doc "Issues a command, its fields as the JSON body."
  @spec command(Plug.Conn.t(), String.t(), String.t(), map(), [{String.t(), String.t()}]) ::
          Plug.Conn.t()
  def command(conn, token, name, fields, headers \\ []) do
    headers
    |> Enum.reduce(conn, fn {header, value}, conn -> put_req_header(conn, header, value) end)
    |> put_req_header("authorization", "Bearer " <> token)
    |> put_req_header("content-type", "application/json")
    |> post("/api/commands/kestrow-field-service.#{name}", Jason.encode!(fields))
  end

  @doc "Asks a query, its parameters in the URL."
  @spec query(Plug.Conn.t(), String.t(), String.t(), map()) :: Plug.Conn.t()
  def query(conn, token, name, params \\ %{}) do
    conn
    |> put_req_header("authorization", "Bearer " <> token)
    |> get("/api/queries/kestrow-field-service.#{name}", params)
  end

  @doc "The capability of a command or a query of the domain."
  @spec capability(String.t()) :: String.t()
  def capability(name), do: "kestrow-field-service." <> name

  @doc "An order as Sales hands it over, without its `order_id`: four FD60 doorsets for Leeds."
  @spec sales_order() :: map()
  def sales_order do
    %{
      quote_reference: "Q-2026-0412",
      customer_name: "Harrow Build Ltd",
      site_address: "Unit 4, Canal Wharf, Leeds",
      postcode: "LS11 5QR",
      requested_from: "2027-01-11",
      requested_to: "2027-01-22",
      lines: [
        %{
          line_id: "4d6c9b8a-1f2e-4a3b-8c7d-6e5f4a3b2c01",
          product_label: "FD60 fire doorset, double leaf",
          configuration: [
            %{attribute: "fire_rating", value: "FD60"},
            %{attribute: "leaf", value: "double"}
          ],
          quantity: 4,
          components: [
            %{sku: "KD-FD60-LEAF", label: "FD60 door leaf", quantity: 2, lead_days: 15},
            %{sku: "KD-HINGE-SS", label: "Stainless hinge", quantity: 6, lead_days: 2}
          ],
          required_qualifications: ["fire_door_installer"],
          install_minutes_per_unit: 240
        }
      ]
    }
  end

  @doc "What Sales asks an estimate with, for that order."
  @spec estimate_params() :: map()
  def estimate_params do
    %{
      required_qualifications: "fire_door_installer",
      install_hours: 16,
      parts_lead_days: 15,
      requested_from: "2027-01-11",
      postcode: "LS11 5QR"
    }
  end
end
