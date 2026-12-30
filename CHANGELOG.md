# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]
### Added
- `sqa screen 'CONDITION'` lists the stocks already in sqa.db whose latest stored
  day meets an SQLite condition over prices and TA-Lib indicators named in it
  (`rsi_14 < 30 AND close > sma_200`), through `SQA::Screener` in `sqa`.
  `--order`, `--limit` and `--columns` shape the table; `--tickers`, `--as-of`,
  `--bars` and `--stale` choose what is screened; `--csv FILE` saves the rows.
  `--save NAME` (with `--description`, `--replace`) saves the screen in the
  screens file, `--named NAME` runs a saved one with any options given laid over
  it, `--all` runs every saved screen (one table each, and one CSV with the
  screen's name in its first column), and `--list` shows them; `--file` names
  another screens file. Reads only
  `SQA::Store.market` and never downloads.

## [0.2.2] - 2026-12-21
### Changed
- `sqa refresh` now runs `SQA::Refresh` (or `SQA::Refresh::Rotating` with
  `--rotate`) from `sqa`, where its batching, rotation and outcome code moved;
  the command only picks one and prints the lines and the tally. Output and
  options are unchanged. Needs the `sqa` 0.0.40 checkout (`asgard dev`) until
  0.0.40 is released.

### Added
- `sqa movers` ranks the stocks already in sqa.db by their return over a period
  (`--period 1d|1w|1m|3m|6m|1y`, trading days; default `1w`) and shows the top
  gainers and losers (`--top`, default 10; `--gainers` or `--losers` for one board),
  each with its 1-day, 1-week, 1-month and 3-month returns and its latest volume
  against its 20-day average. `--min-volume RATIO` keeps only moves on heavy trading;
  `--csv FILE` saves both boards. Reads only `SQA::Store.market` and never downloads:
  stocks whose newest price is older than the newest in the store are left out and
  named, with a pointer to `sqa refresh`.

## [0.2.1] - 2026-12-20
### Added
- `sqa refresh [TICKER...]` downloads newer daily prices into sqa.db: every stock already
  in the store when no tickers are named, otherwise the named tickers (full history the
  first time). By default every stale ticker comes from Alpaca (needs `APCA_API_KEY_ID`
  and `APCA_API_SECRET_KEY`): tickers whose newest stored bar falls on the same day share
  `SQA::DataFrame::Alpaca.recent_many` calls of up to 100 tickers each, so the whole store
  updates in a few requests. A new ticker is downloaded on its own with `SQA::Stock.new`.
  `--rotate` fetches one ticker at a time instead, dealing tickers across the price sources
  (`--sources`, default `alpaca,yahoo_finance,fmp,alpha_vantage`): the first ticker goes
  to the first source, the next to the next. A ticker one source cannot serve is tried on
  the others; a source that answers with a rate limit or used-up quota is dropped for the
  rest of the run. Either way a ticker that already has the last completed session is
  skipped without a request. One line per ticker reports the bars added and the source,
  or says plainly that it is still stale.

### Changed
- Require `sqa >= 0.0.40`, the first `sqa` with `SQA::DataFrame::Alpaca`.
- Unknown options are refused, with a suggestion, instead of being taken as arguments
  (`sqa refresh --retate` used to try to download a ticker named `--retate`).

## [0.2.0] - 2026-12-14
### Added
- `sqa chart` draws a price chart inline in iTerm2: candlesticks (or `--type line`) with
  moving averages (`--sma 20,50`, or `none`) over a volume panel, for the last `--days`
  calendar days in sqa's market store. `--output` writes `.png/.svg/.pdf/.html` or the
  Vega-Lite `.json` instead. Built on the new `sqa-chart` gem; needs `vl-convert` on `PATH`
  and iTerm2's `imgcat` for display.
- `sqa dashboard` writes sqa-chart's interactive HTML dashboard for one stock (candles,
  moving averages, Bollinger bands, volume profile, RSI, MACD, oscillators, peer
  performance, drawdown, return heatmap, snapshot grid) over the last `--days` (default
  365, at least 30) and opens it in the browser. `--peers` (default `spy`) sets the
  comparison tickers, `--output` the file (default `TICKER_dashboard.html`; `.json` writes
  the Vega spec), `--no-open` skips the browser, and `--refresh` downloads newer prices for
  the ticker, peers and SPY first. Needs no `vl-convert` or iTerm2.

### Changed
- Require `sqa >= 0.0.39`, the first released `sqa` backed by the SQLite stores.
- Require `sqa-chart >= 0.1.0`, the first released version (adds `SQA::Chart::Dashboard`).
- The executable is renamed from `sqa-cli` to `sqa` (`bin/sqa`). The gem is still `sqa-cli`
  (`gem install sqa-cli`, `require "sqa-cli"`).
- `analyze` output is redesigned: a color-coded SUMMARY (▲ / ▼ / ■ plus bright green / red /
  yellow; plain symbols when piped or under `NO_COLOR`) comes first, then tables per section.
  FPOP is labelled as hindsight, and rows with fewer than `--fpop-periods` days of data behind
  them are marked incomplete. Section headings in every command use the new `SQA::CLI::Style`.
- The CLI is now built on [Thor](https://github.com/rails/thor) (`SQA::CLI::App`), replacing the
  home-grown `Dispatcher` and per-command `OptionParser` code. Commands, options, short flags and
  defaults are unchanged. What differs:
  - Help is Thor's: `sqa help COMMAND` (and `sqa COMMAND --help`) lists options with
    their defaults and allowed values.
  - List options (`--indicators`, `--methods`, `--strategies`, `--tickers`) accept spaces as well
    as commas.
  - Errors (unknown command, invalid option value, a failing command) go to stderr, exit status 1.
  - Thor adds a `tree` command and `--no-FLAG` forms for boolean options.
- Command classes take an options hash (`Commands::Show.new(ticker: 'MSFT').execute`) instead of
  an argv array, and declare `DEFAULTS` / `OPTION_TYPES` / `DESCRIPTION` constants.
- `help`, `version` and `finviz` no longer load the `sqa` gem.

### Removed
- `SQA::CLI::Dispatcher`.
- The `Rakefile` and the `rake` dev dependency: every task (tests, quality gates, build,
  release) runs through asgard.

### Fixed
- `analyze`: the regime's `Trend:` and the history's `(ended …)` were always blank (read keys
  `MarketRegime` never returns); they now show the price vs its moving average and real dates.
- `genetic` no longer fails with `private method 'rsi_trade_signal' called` when backtesting evolved strategies.
- `indicators` lists the TA-Lib indicators again (it showed only `help`); they are read from the
  `SQA::TAI::*` category modules that `SQAI` extends.
- `optimize`: stocks are aligned to the dates they all have prices for, so histories of different
  lengths no longer crash the optimizer; `--risk-metrics` uses `Array#standard_deviation`;
  `--method variance` / `risk_parity` no longer fail printing a return they don't compute;
  `--method efficient_frontier` passes the right keyword to the optimizer.
- `kbs --backtest` no longer crashes (fixed in `sqa`'s `SQA::Backtest`).
- `bin/sqa` activates the checkout's bundle before loading anything
  (`SQA::CLI::LaunchBundle`), resolving a relative `BUNDLE_GEMFILE` against
  the checkout. Fixes `cannot load such file -- sqa` when run from source.

## [0.1.0] - 2026-12-13
- Coordinated version bump to v0.1.0 across the SQA workspace.

## [0.0.2] 2025-11-12
### Added
- New `show` command to display stock price data with technical indicators in ASCII table format
  - Supports any TA-Lib technical indicator dynamically via sqa-tai gem
  - Displays timestamp, price, dollar change, percentage change, and indicator values
  - Customizable timeframe (default: 30 days)
  - Multiple indicators can be specified via comma-separated list
  - CSV export functionality with `--csv FILE` option
  - Clean numeric output with properly aligned decimals (2 decimal places for display, 3 for CSV)
  - CSV output uses `adj_close_price` as column header for clarity
- New `indicators` command to list all available TA-Lib technical indicators
  - Lists 134+ available indicators from the sqa-tai gem
  - Default view shows flat list in 6 columns
  - Grouped view (`--grouped`) organizes indicators by category (Overlap Studies, Momentum, Volume, Volatility, etc.)
  - Dynamically fetched from SQAI module for automatic updates
- MkDocs documentation website with comprehensive guides
- GitHub Actions workflow for automatic documentation deployment

### Changed
- Enhanced `analyze` command to show timestamps alongside index references in FPOP analysis output
- Updated command help text to reference `indicators` command for listing available indicators
- Added `tty-table` gem dependency for ASCII table rendering

### Added
- Initial release of SQA CLI
- Core commands: help, version
- Analysis commands: analyze, backtest, pattern, genetic, kbs, stream, optimize
- FPOP (Future Period of Performance) analysis
- Market regime detection
- Seasonal pattern analysis
- Strategy backtesting with multiple strategies (RSI, MACD, Bollinger Bands, etc.)
- Pattern discovery for profitable trading patterns
- Genetic programming for strategy parameter optimization
- Knowledge-based strategy using RETE inference engine
- Real-time price streaming simulation
- Portfolio optimization and risk management
- Command-based architecture for easy extensibility
- Integration with SQA gem for financial analysis
- Debug support using debug_me gem
- Comprehensive test suite using Minitest
- Code quality checks with RuboCop

[Unreleased]: https://github.com/madbomber/sqa-cli/compare/v0.2.1...HEAD
[0.2.1]: https://github.com/madbomber/sqa-cli/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/madbomber/sqa-cli/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/madbomber/sqa-cli/releases/tag/v0.1.0
[0.0.2]: https://github.com/madbomber/sqa-cli/releases/tag/v0.0.2
