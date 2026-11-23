defmodule KestrowFieldServiceWeb.PageController do
  use KestrowFieldServiceWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
