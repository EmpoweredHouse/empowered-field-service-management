defmodule FieldServiceWeb.Plugs.LongPollBodyTest do
  use FieldServiceWeb.ConnCase, async: true

  alias FieldServiceWeb.Endpoint

  @bound 524_288

  test "a long-poll request at the bound is read, and the socket answers each of its messages" do
    # The browser joins the messages a page sends at once into one request, a line each.
    token = open_long_poll()
    body = heartbeat("1", 262_143) <> "\n" <> heartbeat("2", 262_144)
    assert byte_size(body) == @bound

    assert body
           |> post_long_poll([{"content-length", "#{@bound}"}], token)
           |> json_response(200) == %{"status" => 200}

    %{"messages" => messages} =
      build_conn() |> get("/live/longpoll", vsn: "2.0.0", token: token) |> json_response(200)

    assert Enum.map(messages, &Jason.decode!/1) == [
             [nil, "1", "phoenix", "phx_reply", %{"status" => "ok", "response" => %{}}],
             [nil, "2", "phoenix", "phx_reply", %{"status" => "ok", "response" => %{}}]
           ]
  end

  test "a long-poll request past the bound, or that does not say its length, is refused" do
    for {name, headers} <- [
          {"past the bound", [{"content-length", "#{@bound + 1}"}]},
          {"chunked", [{"transfer-encoding", "chunked"}]},
          {"chunked, with a length", [{"content-length", "5"}, {"transfer-encoding", "chunked"}]},
          {"no length", []},
          {"a repeated length", [{"content-length", "5"}, {"content-length", "5"}]},
          {"a malformed length", [{"content-length", "5, 5"}]},
          {"a negative length", [{"content-length", "-5"}]}
        ] do
      conn = post_long_poll("small", headers)

      assert json_response(conn, 413) == %{"status" => 413}, name
      assert get_resp_header(conn, "connection") == ["close"], name
    end
  end

  test "every long-poll path the endpoint serves is bounded" do
    paths = for {path, _socket, options} <- Endpoint.__sockets__(), options[:longpoll], do: path
    assert "/live" in paths

    for path <- paths do
      conn =
        build_conn()
        |> put_req_header("content-length", "#{@bound + 1}")
        |> post(path <> "/longpoll")

      assert json_response(conn, 413) == %{"status" => 413}, path
    end
  end

  test "the endpoint serves HTTP/1 alone, where a body ends at the length it says" do
    assert Endpoint.config(:http)[:http_2_options][:enabled] == false
  end

  test "a long-poll request past the bound is answered before its body arrives" do
    # Over a real connection: the client sends the headers alone, and waits.
    options = Keyword.merge(Endpoint.config(:http), port: 0, startup_log: false)
    server = start_supervised!({Bandit, [plug: Endpoint] ++ options})
    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)
    {:ok, socket} = :gen_tcp.connect(~c"127.0.0.1", port, [:binary, active: false])

    :ok =
      :gen_tcp.send(socket, [
        "POST /live/longpoll HTTP/1.1\r\nhost: localhost\r\n",
        "content-type: application/x-ndjson\r\ncontent-length: 7900000\r\n\r\n"
      ])

    assert "HTTP/1.1 413 " <> _rest = read_until_closed(socket)
  end

  # What the server sends until it closes the connection, which must be within five seconds.
  defp read_until_closed(socket, read \\ "") do
    case :gen_tcp.recv(socket, 0, 5_000) do
      {:ok, data} -> read_until_closed(socket, read <> data)
      {:error, :closed} -> read
    end
  end

  defp open_long_poll do
    %{"status" => 410, "token" => token} =
      build_conn() |> get("/live/longpoll?vsn=2.0.0") |> json_response(200)

    token
  end

  # A message the socket answers itself, padded to `bytes`.
  defp heartbeat(ref, bytes) do
    message = &Jason.encode!([nil, ref, "phoenix", "heartbeat", %{"padding" => &1}])
    message.(String.duplicate("x", bytes - byte_size(message.(""))))
  end

  defp post_long_poll(body, headers, token \\ "none") do
    build_conn()
    |> prepend_req_headers([{"content-type", "application/x-ndjson"} | headers])
    |> post("/live/longpoll?" <> URI.encode_query(vsn: "2.0.0", token: token), body)
  end
end
