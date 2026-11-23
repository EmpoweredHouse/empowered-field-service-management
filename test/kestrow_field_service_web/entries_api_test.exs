defmodule KestrowFieldServiceWeb.EntriesApiTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false
  use EhOsContract.Auth.Testing

  defp command(conn, token, capability, params) do
    conn
    |> put_req_header("authorization", "Bearer " <> token)
    |> put_req_header("content-type", "application/json")
    |> post("/api/commands/#{capability}", Jason.encode!(params))
  end

  test "every command refuses a credential without its capability", %{conn: conn} do
    assert_every_entry_refuses([KestrowFieldService.Contracts.Entries], %{
      "kestrow-field-service.record_entry" =>
        &command(conn, &1, "kestrow-field-service.record_entry", %{entry_id: "e-1", amount: 10}),
      "kestrow-field-service.flag_entry" =>
        &command(conn, &1, "kestrow-field-service.flag_entry", %{entry_id: "e-1"})
    })
  end

  test "a clerk records an entry", %{conn: conn} do
    token = credential("u-clerk", ["kestrow-field-service.record_entry"])

    conn =
      command(conn, token, "kestrow-field-service.record_entry", %{entry_id: "e-2", amount: 10})

    assert conn.status in 200..299, conn.resp_body
  end

  test "a call without a credential is refused", %{conn: conn} do
    assert %{status: 401} = post(conn, "/api/commands/kestrow-field-service.record_entry", %{})
  end
end
