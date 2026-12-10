defmodule FieldService.Contracts.WorkforceScenariosTest do
  # A query's scenario writes its read model's table in a sandboxed transaction of its own.
  use ExUnit.Case, async: false
  use EhosContract.ScenarioCase, contract: FieldService.Contracts.Workforce
end

defmodule FieldService.Contracts.OrdersScenariosTest do
  use ExUnit.Case, async: false
  use EhosContract.ScenarioCase, contract: FieldService.Contracts.Orders

  # A query reads today, for a kit line still open: the scenarios' own first day.
  setup do
    Hammox.stub(FieldService.ClockMock, :today, fn -> ~D[2026-01-01] end)
    :ok
  end
end

defmodule FieldService.Contracts.KittingScenariosTest do
  use ExUnit.Case, async: false
  use EhosContract.ScenarioCase, contract: FieldService.Contracts.Kitting

  # A query reads today, for a kit line still open: the scenarios' own first day.
  setup do
    Hammox.stub(FieldService.ClockMock, :today, fn -> ~D[2026-01-01] end)
    :ok
  end
end

defmodule FieldService.Processes.OrderToInstallationScenariosTest do
  use ExUnit.Case, async: true
  use EhosContract.ScenarioCase, process: FieldService.Processes.OrderToInstallation
end

defmodule FieldService.DomainExamplesTest do
  use ExUnit.Case, async: true
  use EhosContract.ScenarioCase, domain: FieldService.Domain
end
