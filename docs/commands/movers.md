# Movers Command

Rank the stocks in sqa.db by their return over a period: the top gainers and losers.

## Synopsis

```bash
sqa movers [--period 1d|1w|1m|3m|6m|1y] [--top COUNT] [--gainers | --losers]
           [--min-volume RATIO] [--csv FILE]
```

## Description

`movers` measures every stock already in sqa.db from its own adjusted closes and
ranks them by their return over the chosen period. It shows two boards, gainers and
losers, and each row carries the stock's 1-day, 1-week, 1-month and 3-month returns
(plus the ranking period when it is 6m or 1y) and its latest volume as a multiple of
its 20-day average.

Periods count trading days: `1d` = 1, `1w` = 5, `1m` = 21, `3m` = 63, `6m` = 126,
`1y` = 252. A stock without enough history for a column shows `—` there and is left
off a board ranked by that period.

Nothing is downloaded. Run `sqa refresh` first. Stocks whose newest price is older
than the newest in the store are left out of the ranking and named under the boards.

## Options

| Option | Default | Meaning |
|---|---|---|
| `-p`, `--period` | `1w` | Period to rank by |
| `-n`, `--top` | `10` | Stocks on each board |
| `-g`, `--gainers` | | Show only the gainers board |
| `-l`, `--losers` | | Show only the losers board |
| `--min-volume RATIO` | | Only stocks whose latest volume is at least RATIO × their 20-day average |
| `--csv FILE` | | Save both boards to a CSV file |

## Quick Start

```bash
sqa refresh                       # bring sqa.db up to date
sqa movers                        # top 10 each way over the last week
sqa movers -p 1d -n 20            # today's 20 biggest moves each way
sqa movers -p 3m --losers         # 3-month losers only
sqa movers --min-volume 2         # only moves on at least 2x normal volume
sqa movers -p 1m --csv movers.csv
```

## Reading the boards

- The ranking column is marked `◆` in the header.
- `Vol×` well above 1 on a big move usually means news (earnings, guidance, a
  downgrade). A big move on ordinary volume is more often drift or a bounce.
- Compare the short and long columns: a stock up sharply this week but down over
  three months is rebounding, not trending.
- The boards rank only the stocks you track in sqa.db, not the whole market.

## See Also

- [CLI Reference](../cli-reference.md)
- [Analyze Command](analyze.md)
