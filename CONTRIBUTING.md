# Contributing

Bug reports, ideas and pull requests are welcome.

> **Never attach a real export**, not even one that `larve` has anonymized, and never paste
> values from one. Rebuild the problem with invented data: a header row and one made-up line
> are nearly always enough.

## Setup

Ruby as in `.ruby-version` (3.3 or newer works).

```sh
bundle install
bundle exec rake test
bundle exec rubocop
```

## Another example config

Add `configs/<export>.yml`. `larve init` drafts it from a file; check every line.
Remarks and other free text are `blank`. The tests make sure that each bundled config is
valid and is found by its own columns.

## Pull requests

- Write a test first where behaviour changes. Test data is invented and stands in the test.
- Commits follow [Conventional Commits](https://www.conventionalcommits.org/) (`feat:`, `fix:`,
  `docs:`, `chore:`, `refactor:`, `test:`); the version and `CHANGELOG.md` are made from them.
- `AGENTS.md` lists the rules the code has to keep. They hold for people too.
