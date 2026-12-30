<div align="center">
  <h1>SQA CLI - Simple Qualitative Analysis</h1>

  <p>Command-line interface for financial market analysis, backtesting, and portfolio optimization.<br/>
      Part of the <a href="https://github.com/MadBomber/sqa">SQA</a> (Simple Qualitative Analysis) ecosystem.</p>
</div>

<table>
<tr>
<td width="30%" valign="middle" align="center">
    <img src="docs/assets/images/sqa.jpg" alt="Ruby Turns Information into Knowledge" width="80%">
  <br/>
</td>
<td width="70%" valign="top">

## Features

- 🎯 **7 Analysis Commands** - Comprehensive market analysis toolkit
- ⚡ **Fast Execution** - Built on the powerful SQA gem
- 📊 **Multiple Strategies** - RSI, MACD, Bollinger Bands, and more
- 🧬 **Genetic Programming** - Evolve optimal strategy parameters
- 🔍 **Pattern Discovery** - Find profitable trading patterns
- 🧠 **Knowledge-Based Strategy** - RETE inference engine for trading rules
- 📈 **Portfolio Optimization** - Modern portfolio theory and risk management
- 🌊 **Real-Time Streaming** - Simulate live market data
- 🎨 **Clean Interface** - Intuitive command structure
- 📚 **Well Documented** - Full documentation at [madbomber.github.io/sqa-cli](https://madbomber.github.io/sqa-cli)

</td>
</tr>
</table>

## Quick Links

- 📘 **[Quick Start Guide](QUICKSTART.md)** - Get started quickly, see what works now
- 💡 **[Usage Examples](USAGE_EXAMPLES.md)** - Comprehensive command examples
- 📊 **[Project Status](STATUS.md)** - Detailed project status and next steps
- 📁 **[Sample Data](data/README.md)** - Sample data documentation

## Installation

### From RubyGems (Recommended)

Once published, install the gem:

```bash
gem install sqa-cli
```

### From Source (Development)

Clone the repository and install dependencies:

```bash
git clone https://github.com/madbomber/sqa-cli.git
cd sqa-cli
bundle install
```

### Local Development

For local development with the SQA gem:

```bash
bundle install
# The Gemfile points to the local SQA gem for development
```

## Usage

```bash
sqa <command> [options]
```

### Available Commands

**Core Commands:**
- `help` - Show help message
- `version` - Show version information

**Chart Commands** (via [sqa-chart](https://github.com/MadBomber/sqa-chart)):
- `chart` - Draw a price chart inline in iTerm2 (needs `vl-convert` and `imgcat`)
- `dashboard` - Write an interactive HTML dashboard and open it in the browser
- `refresh` - Download newer daily prices into sqa.db (every stored stock, or the tickers named), from Alpaca in batches of up to 100 tickers; `--rotate` spreads one-ticker requests across all four sources instead

**Analysis Commands:**
- `movers` - Rank the stocks in sqa.db: top gainers and losers over 1d/1w/1m/3m/6m/1y, with volume against the 20-day average
- `screen` - List the stocks in sqa.db whose latest day meets a condition over prices and TA-Lib indicators (`rsi_14 < 30 AND close > sma_200`); screens can be saved and run by name
- `analyze` - Run various analysis methods (FPOP, regime, seasonal)
- `backtest` - Run strategy backtests on historical data
- `genetic` - Evolve strategy parameters using genetic programming
- `pattern` - Discover profitable trading patterns
- `kbs` - Knowledge-based strategy using RETE inference
- `stream` - Simulate real-time price streaming
- `optimize` - Portfolio optimization and risk management

### Examples

```bash
# Show version
sqa version
sqa --version
sqa -v

# Show help
sqa help
sqa --help
sqa -h

# Charts
sqa chart -t IBM                        # candlesticks + SMA 20/50, inline in iTerm2
sqa dashboard -t NVDA                   # interactive dashboard of the last year vs SPY, in the browser
sqa dashboard -t KO -d 1095 -p spy,pep  # three years, two peers
sqa dashboard -t IBM --no-open -o ibm.html
sqa refresh                            # bring every stock in sqa.db up to date
sqa refresh nvda amd                    # just these (downloads full history the first time)
sqa refresh --rotate                   # one ticker at a time across alpaca, yahoo_finance, fmp, alpha_vantage

# Winners and losers among the stocks in sqa.db
sqa movers                              # top 10 each way over the last week
sqa movers -p 1d -n 20                  # today's 20 biggest moves each way
sqa movers -p 3m --losers --min-volume 2

# Screen the stocks in sqa.db on prices and indicators
sqa screen 'rsi_14 < 30 AND close > sma_200' -o rsi_14
sqa screen -o 'roc_1 DESC' -n 10        # no condition: top gainers
sqa screen 'rsi_14 < 30' --save oversold
sqa screen --named oversold
sqa screen --all                        # every saved screen, one table each

# Run stock analysis
sqa analyze --ticker AAPL --methods all
sqa analyze --ticker MSFT --methods fpop,regime

# Backtest strategies
sqa backtest --ticker AAPL --strategy RSI
sqa backtest --ticker GOOGL --compare

# Discover patterns
sqa pattern --ticker AAPL --min-gain 10
sqa pattern --ticker TSLA --min-gain 15 --generate

# Genetic programming
sqa genetic --ticker AAPL --population 30 --generations 20

# Knowledge-based strategy
sqa kbs --ticker AAPL --rules default --backtest

# Real-time streaming simulation
sqa stream --ticker AAPL --strategies RSI,MACD

# Portfolio optimization
sqa optimize --tickers AAPL,MSFT,GOOGL --method sharpe
```

## Development

### Running Tests

```bash
asgard test
```

Or run tests directly:

```bash
ruby -Ilib:test test/sqa/cli/version_test.rb
```

### Running Linters

```bash
asgard rubocop_check
```

### Auto-correct Linting Issues

```bash
asgard rubocop_fix
```

### Run All Tests and Linters

```bash
asgard all
```

### Interactive Console

```bash
asgard console
```

## SQA Ecosystem

`sqa-cli` is part of the SQA project:

- **[sqa](https://github.com/MadBomber/sqa)** - Core trading strategy framework and analysis library
- **[sqa-tai](https://github.com/MadBomber/sqa-tai)** - 136 technical analysis indicators (TA-Lib wrapper)
- **[sqa-cli](https://github.com/MadBomber/sqa-cli)** - Command-line interface (this tool)

SQA provides a complete Ruby ecosystem for financial analysis:
- 📊 Technical analysis and backtesting
- 🔍 Pattern recognition and discovery
- 📈 Portfolio optimization and risk management
- 🌊 Real-time market data streaming
- 🧠 Knowledge-based trading strategies with AI integration

## Architecture

This CLI follows a command-based architecture inspired by modern CLI tools:

```
sqa-cli/
├── bin/
│   └── sqa                          # Executable entry point
├── lib/
│   ├── sqa.rb                       # Main module loader
│   └── sqa/
│       └── cli/
│           ├── version.rb           # Version constant
│           ├── app.rb               # Thor application (options, help, dispatch)
│           └── commands/
│               ├── base.rb          # Base command class
│               ├── analyze.rb       # Stock analysis
│               ├── backtest.rb      # Strategy backtesting
│               ├── genetic.rb       # Genetic programming
│               ├── pattern.rb       # Pattern discovery
│               ├── kbs.rb           # Knowledge-based strategy
│               ├── stream.rb        # Real-time streaming
│               └── optimize.rb      # Portfolio optimization
├── test/                            # Minitest tests
│   ├── test_helper.rb
│   └── sqa/
│       └── cli/
│           ├── version_test.rb
│           ├── app_test.rb
│           └── commands/
│               └── base_test.rb
├── Gemfile                          # Dependencies
├── .loki                            # asgard tasks
└── README.md                        # This file
```

### Key Components

- **App**: The [Thor](https://github.com/rails/thor) application. Declares every command's options and help, and dispatches to a command class
- **Commands::Base**: Base class for the command classes; merges defaults into the parsed options and holds shared output helpers
- **DebugMe Integration**: Built-in debugging support using debug_me gem

### Adding New Commands

1. Create a command class in `lib/sqa/cli/commands/`. It takes an options hash, so it can be built and run directly in a test:

```ruby
# lib/sqa/cli/commands/my_command.rb
require_relative 'base'

module SQA
  module CLI
    module Commands
      class MyCommand < Base
        DEFAULTS     = { my_option: 'default' }.freeze
        OPTION_TYPES = {}.freeze # e.g. { count: :integer, names: :list }
        DESCRIPTION  = <<~TEXT
          Description of what this command does.
        TEXT

        def execute
          print_header 'My Command'
          # Your command logic here; options are in @options
        end
      end
    end
  end
end
```

2. Declare it in the Thor app. `opt` takes its default from the class's `DEFAULTS`:

```ruby
# lib/sqa/cli/app.rb
require_relative 'commands/my_command'

desc 'my_command', 'One-line summary shown in the command list'
long_desc Commands::MyCommand::DESCRIPTION, wrap: false
opt Commands::MyCommand, :my_option, type: :string, banner: 'VALUE', desc: 'Description'
def my_command = run_command(Commands::MyCommand)
```

3. The command is now available: `sqa my_command --help`

## Documentation

Full documentation available at:
- **Online**: [madbomber.github.io/sqa-cli](https://madbomber.github.io/sqa-cli)
- **Getting Started**: [QUICKSTART.md](QUICKSTART.md)
- **Examples**: [USAGE_EXAMPLES.md](USAGE_EXAMPLES.md)
- **Architecture**: Detailed in this README

## Contributing

Bug reports and pull requests are welcome at https://github.com/MadBomber/sqa-cli.

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/my-feature`)
3. Commit your changes (`git commit -am 'Add some feature'`)
4. Push to the branch (`git push origin feature/my-feature`)
5. Create a Pull Request

## Building and Releasing the Gem

### Build the Gem

```bash
asgard build
```

This creates `pkg/sqa-cli-X.Y.Z.gem`.

### Install Locally

```bash
asgard install
```

### Release to RubyGems

Ensure you're authenticated with RubyGems:

```bash
gem signin
```

Then release:

```bash
asgard release
```

This will:
1. Create a git tag for the version
2. Build the gem
3. Push to rubygems.org

## License

The gem is available as open source under the terms of the [MIT License](LICENSE.txt).

## Acknowledgments

- [SQA](https://github.com/MadBomber/sqa) - The underlying analysis framework
- [SQA-TAI](https://github.com/MadBomber/sqa-tai) - Technical analysis indicators
- [TA-Lib](https://ta-lib.org/) - Technical analysis library

## Support

- 🐛 Issues: [GitHub Issues](https://github.com/MadBomber/sqa-cli/issues)
- 📚 Docs: [Documentation Site](https://madbomber.github.io/sqa-cli)
- 💬 Discussions: [GitHub Discussions](https://github.com/MadBomber/sqa-cli/discussions)
