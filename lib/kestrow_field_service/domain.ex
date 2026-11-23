defmodule KestrowFieldService.Domain do
  @moduledoc """
  The words this application's contracts share: its contexts, the glossary of each, and who acts
  in them. A word a contract names a thing with (an aggregate, a field) is a `term` of its
  context's glossary; `mix eh_os_contract.check` lists, as a notice, each word no term covers.

  Its `name` is the application's name in EHOS, so its capabilities are `kestrow-field-service.<command>`
  and its roles `kestrow-field-service.<actor>`. The vocabulary is in `deps/eh_os_contract/packages/eh_os_contract/docs/contract.md`.
  """

  use EhOsContract.Domain, name: :"kestrow-field-service", language: :en

  # `:supporting` while it holds the example alone: `mix eh_os_contract.check` holds a context of
  # a `:core` subdomain to deciding, which the first one the application really runs should.
  subdomain(:example, "Example", type: :supporting)

  context :entries, "Entries", subdomain: :example do
    term("Entry", definition: "An amount a clerk records, which an auditor may flag")
    term("Amount", definition: "What an entry records, a whole number")
  end

  actor(:clerk, :human, "Clerk")
  actor(:auditor, :human, "Auditor")

  # The seed's, which records sample data in an ephemeral environment (`KestrowFieldService.Seed`): a command
  # it issues names it in `by:`, beside the person who issues it.
  actor(:sample_data, :system, "Sample data")
end
