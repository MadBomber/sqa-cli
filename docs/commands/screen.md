# Screen Command

List the stocks in sqa.db whose latest stored day meets a condition.

!!! warning "Educational tool"
    A screen finds stocks whose numbers match a condition. It is not advice
    and says nothing about what a stock will do next.

## Synopsis

```bash
sqa screen ['CONDITION'] [--order SQL] [--limit COUNT] [--columns NAMES]
           [--tickers KO,IBM,...] [--as-of DATE] [--bars COUNT] [--stale]
           [--named NAME] [--save NAME [--description TEXT] [--replace]]
           [--file FILE] [--csv FILE]
sqa screen --all [--limit COUNT] [--tickers KO,IBM,...] [--as-of DATE] [--bars COUNT]
           [--stale] [--file FILE] [--csv FILE]
sqa screen --list [--file FILE]
```

## Description

`screen` is the command-line front of `SQA::Screener` in the `sqa` gem. The
condition is an SQLite expression over one row per stock. Its columns are prices
and [TA-Lib](https://ta-lib.org) indicators, written by name; the screener reads
the names in the condition, computes those values for every stock, and keeps the
stocks whose row meets the condition.

Put the condition in quotes, so the shell passes it as one argument.

| Name | Meaning |
|---|---|
| `close`, `open`, `high`, `low`, `volume` | The latest bar's prices |
| `rsi_14` | An indicator and its settings: RSI over 14 days |
| `close_prev`, `close_prev5` | The value one bar back, or five |
| `sma_20_volume` | An indicator over another column: the 20-day average volume |
| `bbands_20_2_upper` | One output of an indicator that has several |

Run `sqa indicators` for the indicators TA-Lib offers.

Nothing is downloaded. Run `sqa refresh` first. Stocks whose newest price is
older than the newest in the store are left out, unless `--stale` is given; the
table then shows each row's date.

## Options

| Option | Default | Meaning |
|---|---|---|
| `-o`, `--order SQL` | | Sort by, such as `'rsi_14 DESC'` |
| `-n`, `--limit COUNT` | | At most COUNT stocks |
| `-c`, `--columns NAMES` | | More columns to show, such as `'atr_14 volume'` |
| `--tickers KO,IBM,...` | every stock | Screen only these stocks |
| `-a`, `--as-of DATE` | newest bar | Screen the bars up to this date |
| `-b`, `--bars COUNT` | `500` | Days of history to load for each stock |
| `--stale` | | Keep stocks whose prices stop before the newest date |
| `-N`, `--named NAME` | | Run a saved screen; other options replace what it saved |
| `-A`, `--all` | | Run every saved screen, one table each |
| `-l`, `--list` | | List the saved screens and stop |
| `--save NAME` | | Save this screen under NAME after running it |
| `--description TEXT` | | With `--save`: what the screen looks for |
| `--replace` | | With `--save`: replace a screen already saved as NAME |
| `--file FILE` | see below | Screens file to read and save to |
| `--csv FILE` | | Save the matching rows to a CSV file |

The global `-t`/`--ticker` option does not apply to `screen`. Use `--tickers`.

## Quick Start

```bash
sqa refresh                                        # bring sqa.db up to date
sqa screen 'rsi_14 < 30 AND close > sma_200' -o rsi_14
sqa screen 'sma_50_prev < sma_200_prev AND sma_50 > sma_200'    # golden cross today
sqa screen 'volume > 2 * sma_20_volume' -o 'roc_1 DESC' -n 10
sqa screen -o 'roc_1 DESC' -n 10                   # no condition: top gainers
sqa screen 'rsi_14 > 70' --tickers ko,ibm,msft --as-of 2026-12-01
sqa screen 'close > sma_50' -c 'rsi_14 atr_14' --csv screen.csv
```

A condition is optional when `--order` is given: every stock is kept and sorted.

## Saved screens

A screen can be saved under a name and run again by that name:

```bash
sqa screen 'rsi_14 < 30 AND close > sma_200' -o rsi_14 \
    --save oversold_uptrend --description 'Oversold above the 200-day SMA'
sqa screen --list
sqa screen --named oversold_uptrend
sqa screen --named oversold_uptrend -n 5 --as-of 2026-12-01
```

A saved screen holds its condition, order, limit and extra columns. Which stocks
and dates it runs over (`--tickers`, `--as-of`, `--bars`, `--stale`) is not saved
and is given at each run. Options given with `--named` replace the saved ones
for that run only.

### Every saved screen at once

```bash
sqa screen --all                      # every saved screen over every stock in sqa.db
sqa screen --all -n 5                 # at most five stocks from each
sqa screen --all --tickers ko,ibm,msft --as-of 2026-12-01
sqa screen --all --csv screens.csv
```

`--all` runs each screen in the screens file in file order and prints one table
for each, headed by the screen's name and description, then a count of the
screens run and how many found a stock. Options given with it are laid over
every screen, as with `--named`. A condition, `--named` and `--save` do not go
with `--all`.

With `--csv`, one file holds every screen's rows: the first column is the
screen's name, followed by each column any screen uses, empty where a screen
does not have it.

A screen that cannot run (a mistyped column name, say) is reported under its
name, the other screens still run, and the command exits non-zero naming the
ones that failed.

The screens file is `~/.config/sqa/screens.yml` (or under `XDG_CONFIG_HOME`),
unless `SQA_SCREENS_FILE` or `screens_file:` in `sqa.yml` names another.
`--file` names one for a single run. It is a YAML file you can also edit by
hand; saving keeps its comments and its other screens.

## Reading the table

- The first column is the ticker, then the close, then every column the
  condition, the order and `--columns` named.
- `—` means the indicator had no value, usually because the stock has too little
  history for it.
- The line under the table gives the count and the date screened.
- The screen covers only the stocks you track in sqa.db, not the whole market.

## See Also

- [Movers](movers.md)
- [CLI Reference](../cli-reference.md)
