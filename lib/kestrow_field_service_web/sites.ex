defmodule KestrowFieldServiceWeb.Sites do
  @moduledoc """
  How the pages shorten a site's address, "Arden Quarter, Coventry CV1": the place ("Arden
  Quarter"), the town ("Coventry") and the two together without the postcode's district
  ("Arden Quarter, Coventry").
  """

  @doc "Arden Quarter, Coventry"
  @spec short(String.t()) :: String.t()
  def short(address) do
    case parts(address) do
      [place] -> place
      parts -> Enum.join([hd(parts), town(address)], ", ")
    end
  end

  @doc "Arden Quarter"
  @spec place(String.t()) :: String.t()
  def place(address), do: hd(parts(address))

  @doc "Coventry CV1, the address's last part"
  @spec district(String.t()) :: String.t()
  def district(address), do: address |> parts() |> List.last()

  @doc "Coventry"
  @spec town(String.t()) :: String.t()
  def town(address) do
    address
    |> parts()
    |> List.last()
    |> String.replace(~r/\s+[A-Z]{1,2}\d[A-Z\d]?(\s+\d[A-Z]{2})?$/, "")
  end

  defp parts(address), do: address |> String.split(",") |> Enum.map(&String.trim/1)
end
