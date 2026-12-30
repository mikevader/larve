<div align="center">

# larve

**Anonymizes CSV, Excel and JSON exports so that they still look and join like the original.**

[![CI](https://github.com/mikevader/larve/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/mikevader/larve/actions/workflows/ci.yml)
[![Gem](https://img.shields.io/gem/v/larve)](https://rubygems.org/gems/larve)
[![Ruby](https://img.shields.io/badge/ruby-%3E%3D%203.3-CC342D)](https://www.ruby-lang.org)
[![Image](https://img.shields.io/badge/ghcr.io-larve-2496ED?logo=docker&logoColor=white)](https://github.com/mikevader/larve/pkgs/container/larve)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

[Install](#install) · [Use](#use) · [Limits](#what-it-does-not-promise) · [Releases](https://github.com/mikevader/larve/releases) · [Contributing](CONTRIBUTING.md)

</div>

A *Larve* is the mask worn at Swiss Fasnacht: the face is another one, the person underneath
still moves the same way. `larve` does that to an export. Names, addresses, AHV numbers and
dates are replaced by invented ones, and whatever belonged together still does.

| | Nachname | Vorname | E-Mail | Strasse | PLZ | Ort | Sprache |
|---|---|---|---|---|---|---|---|
| before | Muster | Eva | eva.muster@example.org | Beispielweg 3 | 6370 | Stans | DE |
| after | Dettling | Sandra | sandra.dettling@example.com | Alpenstrasse 57 | 7232 | Furna | DE |

- **Valid, not real.** Postcode, town and canton belong together, AHV numbers, GLNs and IBANs
  have correct check digits, and no email can ever be delivered.
- **Groups stay groups.** Equal values stay equal in every file of a run: two people with one
  phone number still share one, and a payment still finds its invoice.
- **Refuses instead of guessing.** A column without a rule stops the run, and the finished
  output is searched for the originals before anything is written.
- **Offline.** No network access, no telemetry, no mapping file.

## Install

With Ruby 3.3 or newer:

```sh
gem install larve
larve help
```

or as a container, which runs without a network:

```sh
docker pull --platform linux/amd64 ghcr.io/mikevader/larve
docker run --rm --platform linux/amd64 --network none --user "$(id -u)" -v "$PWD:/data" \
  ghcr.io/mikevader/larve run -o out customers.xlsx
```

The image is built for amd64 only; with `--platform` it also runs on Apple silicon.

## Use

```sh
larve run -c customers.yml -c invoices.yml -o out customers.xlsx invoices.xlsx
```

Files that belong together go into **one** run; only then do they still match. The output keeps
its file names, columns and format. If one file fails, none is written.

A config says what each column holds; the one that fits a file is found by its column names.
[`configs/customers.yml`](configs/customers.yml) is an example for a list of customers, with
name, address, date of birth and the like. It is built in, so a file with these columns needs
no `-c`.

### A config for your file

Let `larve` draft one from the column names, decide what it left `undecided`, and run:

```sh
larve init customers.csv > customers.yml
larve run -c customers.yml -o out customers.csv
```

```yaml
name: customers
header_row: 1        # the row with the column names
preamble: blank      # rows above it: blank (default) or keep
columns:
  Kundennummer: { type: number, prefix: "KD-" }
  Kunde: { type: full_name, order: last_first }
  Status: keep
  Bemerkung: blank
```

In JSON a column is the path to a value: `customers[].address.city`.

| Type | Becomes |
|---|---|
| `first_name`, `last_name`, `full_name` | another name; a first name of the same gender. `order: last_first` for "Muster Eva" |
| `organization` | an invented company |
| `email` | an address at `example.com`, following the person's new name if the old one did |
| `phone` | a Swiss number in the same formatting; mobile stays mobile |
| `street`, `house_number`, `zip`, `city`, `canton`, `country` | together one address at another real place in the same language region. `group` tells two addresses in one row apart |
| `address` | the same, for "Dorfstrasse 12, 8000 Zürich" in one value |
| `ahv`, `gln`, `iban` | a number with valid check digits |
| `number` | any other identifier, in the same shape: `2026-0004` → `2026-0731`. `prefix` stays |
| `date` | all dates move back by the same number of weeks, so order, intervals and weekdays stay |
| `date_of_birth` | a date one to six months away |
| `amount` | unchanged, or multiplied by `--scale-amounts` |
| `blank`, `filler` | nothing, or harmless text of about the same length. For free text |
| `keep` | unchanged |

Blank stays blank. A value that isn't what its type says, such as an AHV number with a wrong
check digit, is replaced by a valid one and counted in the report.

### In a pipeline

```sh
produce-export | larve run -c customers.yml -f csv - > anonymized.csv
```

The result goes to stdout or the output folder, the report and errors to stderr. The exit
status is 0 when everything was written, 1 when the run was refused or failed, 2 for a wrong
call. Messages name files, rows and columns, **never values**, so they are safe in a CI log.

Anonymize where the original data is and let only the result leave that place.

From Ruby:

```ruby
require "larve"

run = Larve::Run.new(configs: [ Larve::Config.load("customers.yml") ])
run.add("customers.csv", File.binread("customers.csv"))
outputs = run.call # => { "customers.csv" => "..." }
```

### The same replacements every time

By default each run uses a random secret that is thrown away, so two runs give different
results and nothing links the output to the input. With a key of your own, in `LARVE_KEY` or
`--key-file`, the same value gets the same replacement in every run, except where that one is
already taken or is itself an original of the new input.

**This is weaker.** Whoever has the key can try out names and see whether they match. Data
made with a key is pseudonymized, not anonymous: guard the key like the original data.

## What it does not promise

`larve` replaces what identifies a person directly. It does not make data anonymous in the
sense of the law on its own, and you decide whether the result is fit for its purpose.

- Someone who knows the original well may recognise an unusual combination of what stays:
  language, gender, amounts, how often somebody ordered.
- How often a name occurs stays visible. The most frequent surname is still the most frequent.
- All dates move by the same number of weeks. Whoever knows one true date knows the others.
- The year in an invoice number stays, although the invoice's date may move into the year before.
- An invented AHV number, IBAN, GLN or phone number may exist by chance. Never use the output
  for real payments, messages or claims.
- The leak check finds originals in kept columns, in another column's spelling too. It does not
  find a nickname or a description of a person. Use `blank` for free text.
- An Excel output holds values and number formats only: no colours, column widths, formulas or
  comments.

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md). Planned: XML.

## Licence and sources

[MIT](LICENSE). Places come from the official directory of towns and cities, source: Federal
Office of Topography swisstopo ([terms](https://www.swisstopo.admin.ch/en/terms-of-use-free-geodata-and-geoservices)).
Name and street lists were written by hand for this project.
