# larve

A Ruby gem and command line that anonymizes CSV, XLSX and JSON exports. `README.md` says what
it does; this file says what must stay true while changing it.

## Commands

```sh
bundle exec rake test     # all tests
bundle exec rubocop       # lint; -a corrects
bundle exec exe/larve     # the command line
```

## Rules

- **No value in a message.** An error, a report or a log names a file, a row and a column. Raise
  `Larve::Error` for what the user can act on; a library's own message may quote the file and is
  never passed on (`Formats.read`, the last `rescue` in `CLI#call`).
- **Fail closed.** What the config doesn't cover stops the run. No default ever means `keep`.
- **All or nothing.** Outputs exist only in memory until every file is finished and checked.
- **One to one.** Different originals never get the same replacement: go through `Mapping`.
- **Independent of order.** A type first notes all its originals, then replaces them, so neither
  file nor row order changes the result. Randomness comes only from `Context#draw`, never `rand`.
- **Offline.** No network access at run time. Lists live in `data/`.
- **No real data**, not even anonymized, in tests, fixtures, issues or commits. Vendors' sample
  files stay out too. `.gitignore` refuses `*.csv` and `*.xlsx`.

## Layout

- `Run` puts files (`Formats`), configs (`ConfigSet`) and types together; `Context` holds what
  the types of one run share.
- `Types::ALL` maps a config's type to its class. A new type needs `#note` if it has a mapping,
  `#replace`, `#broken?` where a value can be invalid, a row in the README and tests.
- `LeakCheck` reads the finished bytes again. It doesn't trust the code that made them.

Conventional commits, signed, through a pull request. The release workflow sets the version from
its tag: leave `lib/larve/version.rb` at 0.0.0.
