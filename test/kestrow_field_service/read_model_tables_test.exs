defmodule KestrowFieldService.ReadModelTablesTest do
  use KestrowFieldService.DataCase, async: true

  test "the read models' tables fit their contracts" do
    EhOsContract.Testing.assert_read_model_tables()
  end
end
