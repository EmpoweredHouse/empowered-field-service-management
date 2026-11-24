defmodule KestrowFieldService do
  @moduledoc """
  KestrowFieldService keeps the contexts that define your domain
  and business logic.

  Contexts are also responsible for managing your data, regardless
  if it comes from the database, an external API or others.
  """
  use Boundary,
    deps: [],
    exports: [
      Access,
      Crews,
      Geography,
      Inbox,
      Kits,
      LogRedaction,
      Operations,
      OrderView,
      People,
      Planning,
      Record,
      Load,
      Schedule,
      Seed.Load,
      Seed.Story,
      Shell,
      WorkingDays
    ]
end
