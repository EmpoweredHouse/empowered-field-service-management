defmodule KestrowFieldService.Repo.Migrations.AddOrderReferences do
  @moduledoc """
  Where each series of order references stands (`order_numbering`); the order reference field
  service gives each order (`order_numbered`) on the rows that list orders; the region of an
  order's postcode; the plan a timeline stage had before it slipped; and a quote reference a
  direct order does not have. Each column is new or newly nullable, so a release that does not
  write it runs on.
  """

  use Ecto.Migration

  def change do
    create table(:order_numbering, primary_key: false) do
      add :series, :text, primary_key: true
      add :first_number, :bigint, null: false
      add :last_reference, :text
      add :next_reference, :text, null: false
    end

    alter table(:order_progress) do
      add :order_reference, :text
      add :region, :text
      modify :quote_reference, :text, null: true, from: {:text, null: false}
    end

    alter table(:order_timeline) do
      add :order_reference, :text
      add :previous_planned_at, :utc_datetime_usec
    end

    alter table(:kit_lines) do
      add :order_reference, :text
    end
  end
end
