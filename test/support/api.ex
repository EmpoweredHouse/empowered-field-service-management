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
end
