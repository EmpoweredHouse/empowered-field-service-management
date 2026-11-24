defmodule KestrowFieldServiceWeb.PageController do
  use KestrowFieldServiceWeb, :controller

  @doc """
  The application's address leads to the planner's first page, the inbox, as Sales' address is
  its pipeline. A sign-in returns here, so whoever signs in lands on the orders to answer.
  """
  def home(conn, _params) do
    redirect(conn, to: ~p"/inbox")
  end
end
