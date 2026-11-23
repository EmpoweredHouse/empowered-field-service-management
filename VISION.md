# KestrowFieldService

<!-- After the name, the thesis in a few words, as "KestrowFieldService: <what it makes possible>". Then
a scenario in a blockquote: one person, one day, what this application lets them do that they
could not do before. Then two or three paragraphs: what it does, and why that matters. -->

<!-- ehos_app:vision -->
## Where this application sits

KestrowFieldService is one part of a company's operating system built on
[EHOS](https://github.com/EmpoweredHouse/eh-os). EHOS turns business processes into applications
with explicit rules, controlled access and a traceable history of every action, around one
question: **does the deployed software still do what the company agreed it should do?** Tests say a
module works, and monitoring says a server is up. Neither notices an invoice that should have gone
out and did not, because code that never ran raises no error.

`ehos_app`, the template the application was generated from, writes this section, and an upgrade
of the template rewrites it. The vision of this application is the rest of the file.

What that asks of an EHOS application:

- **It owns one part of the business**: its process, its words, its rules and its data. No other
  application reads its data, and it reads no other's.
- **Its process is an agreement written as code**: a domain and a contract per process, in
  `lib/kestrow_field_service/contracts/`, with the commands, the events they may emit, the rules that must
  hold, and the promises made to the person who owns the process ("within three days of a case
  being opened, it is filed or flagged for review"). That person approves the contract.
- **What happens is recorded in the same words**, and compared with the agreement for as long as
  the application runs: which declared steps never ran, what happened that nobody declared, which
  promises were broken.
- **People, other applications and AI agents use the same commands**, each within the authority
  EHOS gave them, and a fact another application needs leaves this one as an event it publishes.

The principles it inherits, from
[EHOS's vision](https://github.com/EmpoweredHouse/eh-os/blob/main/docs/VISION.md#platform-principles),
which its own principles below may narrow and never contradict:

1. A business outcome, not a technical action, is what counts as done.
2. This application owns its meaning, its rules and its authoritative data.
3. It cooperates through explicit contracts, and a change to one accounts for whoever depends on it.
4. People, applications and agents use the same governed commands, within their authority.
5. Automation stays within explicit boundaries; a defined exception needs a human decision.
6. Actions, decisions and outcomes are traceable to who made them, and why.
<!-- /ehos_app:vision -->

## The process it owns

<!-- The business process this application owns, and who owns it: the person who approves its
contracts. What starts a run of it, and what ends one. -->

## Who it is for

<!-- The people who use it, each with the job they do through it and what tells them it worked. -->

## Principles

<!-- Numbered, each one sentence and then why. A principle settles a design question: when two
choices are both correct, the principle says which one this application makes. They may narrow
EHOS's principles above, never contradict them. -->

## What it will not do

<!-- What it deliberately leaves out, including what belongs to another application. -->

## Where it is heading

<!-- What comes next, and what is still open. -->
