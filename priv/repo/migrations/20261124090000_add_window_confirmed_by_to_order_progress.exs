defmodule KestrowFieldService.Repo.Migrations.AddWindowConfirmedByToOrderProgress do
  @moduledoc """
  Who first confirmed each order's window, by their EHOS subject, and a column for their name,
  which is never written: `order_status` and `schedule_board` fill it from EHOS's people when
  they are read. Empty until the read model is rebuilt from the log.
  """

  use Ecto.Migration

  def change do
    alter table(:order_progress) do
      add :window_confirmed_by, :text
      add :window_confirmed_by_name, :text
    end
  end
end
