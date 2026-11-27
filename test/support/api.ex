defmodule KestrowFieldServiceWeb.Api do
  @moduledoc """
  Calls of `/api` as a client makes them, for the tests of the contracts' entry points. A call
  runs at the test's time (`KestrowFieldService.DataCase.now/1`), and is made with a credential
  the test signed (`EhOsContract.Auth.Testing.credential/2`), or as a person, `{subject,
  capabilities}`, with a credential signed for the call at that time, so it holds however far the
  test moves its time.
  """

  # Outside every boundary, as the test cases are: it runs a call at the test's time.
  use Boundary, top_level?: true, check: [in: false, out: false]

  import Phoenix.ConnTest
  import Plug.Conn

  alias KestrowFieldService.DataCase

  @endpoint KestrowFieldServiceWeb.Endpoint

  @typedoc "Who calls: a credential, or a person by subject and capabilities."
  @type caller :: String.t() | {String.t(), [String.t()]}

  @doc "Issues a command, its fields as the JSON body."
  @spec command(Plug.Conn.t(), caller(), String.t(), map(), [{String.t(), String.t()}]) ::
          Plug.Conn.t()
  def command(conn, caller, name, fields, headers \\ []) do
    DataCase.at_now(fn ->
      headers
      |> Enum.reduce(conn, fn {header, value}, conn -> put_req_header(conn, header, value) end)
      |> put_req_header("authorization", "Bearer " <> bearer(caller))
      |> put_req_header("content-type", "application/json")
      |> post("/api/commands/kestrow-field-service.#{name}", Jason.encode!(fields))
    end)
  end

  @doc "Asks a query, its parameters in the URL."
  @spec query(Plug.Conn.t(), caller(), String.t(), map()) :: Plug.Conn.t()
  def query(conn, caller, name, params \\ %{}) do
    DataCase.at_now(fn ->
      conn
      |> put_req_header("authorization", "Bearer " <> bearer(caller))
      |> get("/api/queries/kestrow-field-service.#{name}", params)
    end)
  end

  @doc "The capability of a command or a query of the domain."
  @spec capability(String.t()) :: String.t()
  def capability(name), do: "kestrow-field-service." <> name

  defp bearer({subject, capabilities}),
    do: EhOsContract.Auth.Testing.credential(subject, capabilities)

  defp bearer(token) when is_binary(token), do: token
end
