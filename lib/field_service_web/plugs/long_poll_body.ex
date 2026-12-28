defmodule FieldServiceWeb.Plugs.LongPollBody do
  @moduledoc """
  Refuses a request to the LiveView socket's long-poll whose body is past 512 KiB, or does not say
  its length, before any of it is read.

  Long-poll is what the browser falls back to where a network blocks WebSockets. Phoenix reads up
  to 8 MB there from anyone, a caller without an account included, and has no option to lower it:
  a few dozen requests that never end would take more memory than the application has. The refusal
  is a 413 that closes an HTTP/1 connection, in the JSON the long-poll answers with, so the
  browser's client connects again.

  The bound is EHOS's own (eh-os D-46). The client joins the messages a page sends at once into
  one request, a form's field that lost the focus and the form's submit for example, each with the
  whole form, so a lower one would refuse a click on a page with a large form.

  It holds over HTTP/1 alone, which is what the endpoint serves (`http_2_options` in
  `config/config.exs`): over HTTP/2 Bandit reads past the length a request says. How many sessions
  a caller opens has no limit, and the other paths keep Bandit's own bounds.

  Phoenix dispatches the sockets before the endpoint's own plugs, so this wraps the endpoint's
  `call/2` from outside, with `@before_compile #{inspect(__MODULE__)}` placed after
  `use Phoenix.Endpoint`.
  """

  @behaviour Plug

  import Plug.Conn

  @path ["live", "longpoll"]
  # The other paths, and the WebSocket: EmpoweredHouse/eh-os#2894.
  @max_bytes 524_288

  @doc false
  defmacro __before_compile__(_env) do
    quote do
      defoverridable call: 2

      def call(conn, opts) do
        case unquote(__MODULE__).call(conn, []) do
          %Plug.Conn{halted: true} = refused -> refused
          conn -> super(conn, opts)
        end
      end
    end
  end

  @impl true
  def init(opts), do: opts

  @impl true
  def call(%Plug.Conn{path_info: @path} = conn, _opts) do
    if bounded?(conn), do: conn, else: refuse(conn)
  end

  def call(conn, _opts), do: conn

  # A body sent in chunks, whose length nobody knows until it ends, and a repeated or malformed
  # length do not say that the body is within the bound. Phoenix reads the body of a POST alone,
  # so a POST must say its length, zero included.
  defp bounded?(conn) do
    case {get_req_header(conn, "content-length"), get_req_header(conn, "transfer-encoding")} do
      {[], []} -> conn.method != "POST"
      {[length], []} -> within?(Integer.parse(length))
      _chunked_or_repeated -> false
    end
  end

  defp within?({bytes, ""}), do: bytes in 0..@max_bytes
  defp within?(_malformed), do: false

  defp refuse(conn) do
    conn
    |> put_resp_header("connection", "close")
    |> put_resp_content_type("application/json")
    |> send_resp(413, ~s({"status":413}))
    |> halt()
  end
end
