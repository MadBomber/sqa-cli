# frozen_string_literal: true

require 'thor'

require_relative 'version'
require_relative 'commands/analyze'
require_relative 'commands/backtest'
require_relative 'commands/chart'
require_relative 'commands/dashboard'
require_relative 'commands/finviz'
require_relative 'commands/genetic'
require_relative 'commands/indicators'
require_relative 'commands/kbs'
require_relative 'commands/movers'
require_relative 'commands/optimize'
require_relative 'commands/pattern'
require_relative 'commands/refresh'
require_relative 'commands/screen'
require_relative 'commands/show'
require_relative 'commands/stream'

module SQA
  module CLI
    # The sqa command line, built on Thor.
    #
    # Thor owns argument parsing, option types, help and dispatch. Each command
    # method below only declares its options and hands the parsed hash to the
    # matching {SQA::CLI::Commands} class, which does the work.
    #
    # @example
    #   SQA::CLI::App.start(%w[show --ticker MSFT --indicators sma,rsi])
    #
    class App < Thor
      HEADER = <<~TEXT
        SQA CLI - Simple Qualitative Analysis Command Line Interface

        A unified interface for financial market analysis using the SQA gem.

      TEXT

      FOOTER = <<~TEXT
        For command-specific help:
          sqa help COMMAND
          sqa COMMAND --help

        Documentation:
          https://github.com/MadBomber/sqa-cli
          https://github.com/MadBomber/sqa
      TEXT

      HELP_FLAGS = %w[-h --help].freeze

      # A mistyped option (sqa refresh --retate) is refused, not taken as a
      # ticker or other argument.
      check_unknown_options!

      class << self
        # A failed command exits non-zero instead of returning quietly.
        def exit_on_failure? = true

        # The name shown in usage lines, whatever launched the process.
        def basename = 'sqa'

        # Prints the command list wrapped in the application header and footer.
        def help(shell, *)
          shell.say HEADER
          super
          shell.say FOOTER
        end

        # Rewrites `COMMAND --help` as `help COMMAND`, the form Thor dispatches.
        #
        # @param argv [Array<String>]
        # @return [Array<String>] argv, or its `help COMMAND` equivalent
        def normalize_argv(argv)
          command, *rest = argv
          return argv unless command && !command.start_with?('-') && rest.intersect?(HELP_FLAGS)

          ['help', command]
        end

        def start(given_args = ARGV, config = {})
          super(normalize_argv(given_args), config)
        end

        # Declares a Thor option whose default comes from the command class,
        # so each default is stated once.
        def opt(command_class, name, **spec)
          method_option(name, default: command_class.defaults[name], **spec)
        end
      end

      map %w[--version -v] => :version

      class_option :ticker, aliases: '-t', type: :string, default: Commands::Base::DEFAULTS[:ticker],
                            banner: 'SYMBOL', desc: 'Stock ticker symbol'
      class_option :verbose, aliases: '-v', type: :boolean, default: false, desc: 'Verbose output'

      desc 'version', 'Show version information'
      def version
        say "sqa version #{VERSION}"
      end

      desc 'indicators', 'List all available TA-Lib technical indicators'
      long_desc Commands::Indicators::DESCRIPTION, wrap: false
      opt Commands::Indicators, :grouped, aliases: '-g', type: :boolean, desc: 'Group indicators by category'
      def indicators = run_command(Commands::Indicators)

      desc 'show', 'Display stock price data with technical indicators'
      long_desc Commands::Show::DESCRIPTION, wrap: false
      opt Commands::Show, :timeframe, aliases: '-f', type: :numeric, banner: 'DAYS',
                                      desc: 'Number of days to display'
      opt Commands::Show, :indicators, aliases: '-i', type: :array, banner: 'sma,rsi,...',
                                       desc: 'Indicators to add (any TA-Lib indicator), comma or space separated'
      opt Commands::Show, :csv, type: :string, banner: 'FILE', desc: 'Save table data to CSV file'
      def show = run_command(Commands::Show)

      desc 'chart', 'Draw a price chart inline in iTerm2 (Vega-Lite via sqa-chart)'
      long_desc Commands::Chart::DESCRIPTION, wrap: false
      opt Commands::Chart, :days, aliases: '-d', type: :numeric, banner: 'DAYS', desc: 'Calendar days to chart'
      opt Commands::Chart, :type, type: :string, enum: Commands::Chart::TYPES, banner: 'TYPE', desc: 'Chart type'
      opt Commands::Chart, :sma, aliases: '-s', type: :array, banner: '20,50',
                                 desc: 'Moving-average periods, comma or space separated (or none)'
      opt Commands::Chart, :width, aliases: '-W', type: :string, banner: 'N|Npx|N%',
                                   desc: 'imgcat display width: cells, pixels, or percent'
      opt Commands::Chart, :output, aliases: '-o', type: :string, banner: 'FILE',
                                    desc: 'Write .png/.svg/.pdf/.html/.json instead of displaying'
      def chart = run_command(Commands::Chart)

      desc 'dashboard', 'Write an interactive HTML dashboard and open it in the browser (sqa-chart)'
      long_desc Commands::Dashboard::DESCRIPTION, wrap: false
      opt Commands::Dashboard, :days, aliases: '-d', type: :numeric, banner: 'DAYS',
                                      desc: 'Calendar days to show (at least 30)'
      opt Commands::Dashboard, :peers, aliases: '-p', type: :array, banner: 'spy,qqq',
                                       desc: 'Comparison tickers, comma or space separated'
      opt Commands::Dashboard, :output, aliases: '-o', type: :string, banner: 'FILE',
                                        desc: 'Write here instead of TICKER_dashboard.html (.json: the Vega spec)'
      opt Commands::Dashboard, :open, type: :boolean, desc: 'Open the page in the browser'
      opt Commands::Dashboard, :refresh, type: :boolean, desc: 'Download newer prices for the ticker, peers and SPY first'
      def dashboard = run_command(Commands::Dashboard)

      desc 'refresh [TICKER...]', 'Download newer daily prices into sqa.db (all stored stocks by default)'
      long_desc Commands::Refresh::DESCRIPTION, wrap: false
      opt Commands::Refresh, :rotate, aliases: '-r', type: :boolean,
                                      desc: 'One ticker at a time across the sources, instead of Alpaca batches'
      opt Commands::Refresh, :sources, aliases: '-s', type: :string, banner: 'alpaca,fmp,...',
                                       desc: 'With --rotate: price sources to rotate through, in order'
      def refresh(*tickers) = run_command(Commands::Refresh, tickers:)

      desc 'movers', 'Rank the stocks in sqa.db: top gainers and losers over a period'
      long_desc Commands::Movers::DESCRIPTION, wrap: false
      opt Commands::Movers, :period, aliases: '-p', type: :string, enum: Commands::Movers::PERIODS.keys,
                                     banner: 'PERIOD', desc: 'Period to rank by'
      opt Commands::Movers, :top, aliases: '-n', type: :numeric, banner: 'COUNT', desc: 'Stocks to show on each board'
      opt Commands::Movers, :min_volume, type: :numeric, banner: 'RATIO',
                                         desc: 'Only stocks whose latest volume is at least RATIO x their 20-day average'
      opt Commands::Movers, :gainers, aliases: '-g', type: :boolean, desc: 'Show only the gainers'
      opt Commands::Movers, :losers, aliases: '-l', type: :boolean, desc: 'Show only the losers'
      opt Commands::Movers, :csv, type: :string, banner: 'FILE', desc: 'Save both boards to a CSV file'
      def movers = run_command(Commands::Movers)

      desc "screen ['CONDITION']", 'List the stocks in sqa.db whose latest day meets a condition'
      long_desc Commands::Screen::DESCRIPTION, wrap: false
      opt Commands::Screen, :order, aliases: '-o', type: :string, banner: 'SQL', desc: "Sort by, such as 'rsi_14 DESC'"
      opt Commands::Screen, :limit, aliases: '-n', type: :numeric, banner: 'COUNT', desc: 'At most COUNT stocks'
      opt Commands::Screen, :columns, aliases: '-c', type: :string, banner: 'NAMES',
                                      desc: "More columns to show, such as 'atr_14 volume'"
      opt Commands::Screen, :tickers, type: :string, banner: 'KO,IBM,...',
                                      desc: 'Screen only these stocks (default: every stock in sqa.db)'
      opt Commands::Screen, :as_of, aliases: '-a', type: :string, banner: 'DATE', desc: 'Screen the bars up to this date'
      opt Commands::Screen, :bars, aliases: '-b', type: :numeric, banner: 'COUNT',
                                   desc: 'Days of history to load for each stock (default: 500)'
      opt Commands::Screen, :stale, type: :boolean, desc: 'Keep stocks whose prices stop before the newest date'
      opt Commands::Screen, :named, aliases: '-N', type: :string, banner: 'NAME',
                                    desc: 'Run a saved screen; other options replace what it saved'
      opt Commands::Screen, :all, aliases: '-A', type: :boolean,
                                  desc: 'Run every saved screen, one table each'
      opt Commands::Screen, :list, aliases: '-l', type: :boolean, desc: 'List the saved screens and stop'
      opt Commands::Screen, :save, type: :string, banner: 'NAME', desc: 'Save this screen under NAME after running it'
      opt Commands::Screen, :description, type: :string, banner: 'TEXT', desc: 'With --save: what the screen looks for'
      opt Commands::Screen, :replace, type: :boolean, desc: 'With --save: replace a screen already saved as NAME'
      opt Commands::Screen, :file, type: :string, banner: 'FILE', desc: 'Screens file to read and save to'
      opt Commands::Screen, :csv, type: :string, banner: 'FILE', desc: 'Save the matching rows to a CSV file'
      def screen(condition = nil) = run_command(Commands::Screen, condition:)

      desc 'analyze', 'Run various analysis methods (FPOP, regime, seasonal)'
      long_desc Commands::ANALYZE_DESCRIPTION, wrap: false
      opt Commands::Analyze, :methods, aliases: '-m', type: :array, banner: Commands::Analyze::METHODS.join(','),
                                       desc: 'Analysis methods, comma or space separated'
      opt Commands::Analyze, :fpop_periods, type: :numeric, banner: 'DAYS', desc: 'FPOP analysis periods'
      opt Commands::Analyze, :regime_window, type: :numeric, banner: 'DAYS', desc: 'Regime detection window'
      def analyze = run_command(Commands::Analyze)

      desc 'backtest', 'Run strategy backtests on historical data'
      long_desc Commands::BACKTEST_DESCRIPTION, wrap: false
      opt Commands::Backtest, :strategy, aliases: '-s', type: :string, enum: Commands::Backtest::STRATEGIES,
                                         banner: 'NAME', desc: 'Strategy to backtest'
      opt Commands::Backtest, :capital, aliases: '-c', type: :numeric, banner: 'AMOUNT', desc: 'Initial capital'
      opt Commands::Backtest, :commission, type: :numeric, banner: 'AMOUNT', desc: 'Commission per trade'
      opt Commands::Backtest, :compare, type: :boolean, desc: 'Compare against all strategies'
      def backtest = run_command(Commands::Backtest)

      desc 'genetic', 'Evolve strategy parameters using genetic programming'
      long_desc Commands::GENETIC_DESCRIPTION, wrap: false
      opt Commands::Genetic, :population, aliases: '-p', type: :numeric, banner: 'SIZE', desc: 'Population size'
      opt Commands::Genetic, :generations, aliases: '-g', type: :numeric, banner: 'COUNT',
                                           desc: 'Number of generations'
      opt Commands::Genetic, :mutation_rate, aliases: '-m', type: :numeric, banner: 'RATE', desc: 'Mutation rate'
      opt Commands::Genetic, :crossover_rate, aliases: '-c', type: :numeric, banner: 'RATE', desc: 'Crossover rate'
      def genetic = run_command(Commands::Genetic)

      desc 'pattern', 'Discover profitable trading patterns'
      long_desc Commands::PATTERN_DESCRIPTION, wrap: false
      opt Commands::Pattern, :min_gain, aliases: '-g', type: :numeric, banner: 'PERCENT', desc: 'Minimum gain percent'
      opt Commands::Pattern, :fpop, aliases: '-f', type: :numeric, banner: 'DAYS',
                                    desc: 'Future period of performance in days'
      opt Commands::Pattern, :min_frequency, aliases: '-m', type: :numeric, banner: 'COUNT',
                                             desc: 'Minimum pattern frequency'
      opt Commands::Pattern, :window, aliases: '-w', type: :numeric, banner: 'DAYS',
                                      desc: 'Inflection detection window'
      opt Commands::Pattern, :max_patterns, aliases: '-n', type: :numeric, banner: 'COUNT',
                                            desc: 'Max patterns to display'
      opt Commands::Pattern, :export, aliases: '-e', type: :string, banner: 'FILE',
                                      desc: 'Export patterns to CSV file'
      opt Commands::Pattern, :generate, type: :boolean, desc: 'Generate and backtest strategies from patterns'
      def pattern = run_command(Commands::Pattern)

      desc 'kbs', 'Knowledge-based strategy using RETE inference'
      long_desc Commands::KBS_DESCRIPTION, wrap: false
      opt Commands::Kbs, :rules, aliases: '-r', type: :string, enum: %w[default custom minimal], banner: 'TYPE',
                                 desc: 'Rule set to use'
      opt Commands::Kbs, :backtest, aliases: '-b', type: :boolean, desc: 'Run backtest with strategy'
      opt Commands::Kbs, :show_rules, type: :boolean, desc: 'Display loaded rules'
      opt Commands::Kbs, :show_facts, type: :boolean, desc: 'Display asserted facts'
      def kbs = run_command(Commands::Kbs)

      desc 'stream', 'Simulate real-time price streaming'
      long_desc Commands::STREAM_DESCRIPTION, wrap: false
      opt Commands::Stream, :strategies, aliases: '-s', type: :array, banner: 'RSI,MACD,...',
                                         desc: 'Strategies to run, comma or space separated'
      opt Commands::Stream, :window, aliases: '-w', type: :numeric, banner: 'SIZE', desc: 'Rolling window size'
      opt Commands::Stream, :updates, aliases: '-u', type: :numeric, banner: 'COUNT',
                                      desc: 'Number of price updates to simulate'
      def stream = run_command(Commands::Stream)

      desc 'optimize', 'Portfolio optimization and risk management'
      long_desc Commands::OPTIMIZE_DESCRIPTION, wrap: false
      opt Commands::Optimize, :tickers, type: :array, banner: 'AAPL,MSFT,...',
                                        desc: 'Tickers in the portfolio, comma or space separated'
      opt Commands::Optimize, :method, aliases: '-m', type: :string, enum: Commands::OPTIMIZE_METHODS,
                                       banner: 'METHOD', desc: 'Optimization method'
      opt Commands::Optimize, :risk_free_rate, type: :numeric, banner: 'RATE', desc: 'Risk-free rate'
      opt Commands::Optimize, :target_return, type: :numeric, banner: 'RETURN',
                                              desc: 'Target return for optimization'
      opt Commands::Optimize, :risk_metrics, type: :boolean, desc: 'Show risk metrics for each stock'
      def optimize = run_command(Commands::Optimize)

      desc 'finviz', "Show today's top gaining/losing stocks (via Finviz)"
      long_desc Commands::Finviz::DESCRIPTION, wrap: false
      opt Commands::Finviz, :gainers, aliases: '-g', type: :boolean, desc: 'Show top gaining stocks (the default)'
      opt Commands::Finviz, :losers, aliases: '-l', type: :boolean, desc: 'Show top losing stocks'
      opt Commands::Finviz, :limit, aliases: '-n', type: :numeric, banner: 'COUNT', desc: 'Number of stocks to show'
      opt Commands::Finviz, :csv, type: :string, banner: 'FILE', desc: 'Save results to CSV file'
      def finviz = run_command(Commands::Finviz)

      no_commands do
        # Builds and runs a command, turning any failure into a Thor error so
        # the process reports it on stderr and exits non-zero.
        #
        # @param command_class [Class] A {SQA::CLI::Commands::Base} subclass
        # @param arguments [Hash] positional arguments, merged over the options
        # @return [void]
        def run_command(command_class, **arguments)
          require 'sqa' if command_class.uses_sqa?
          command_class.new(options.to_h.transform_keys(&:to_sym).merge(arguments)).execute
        rescue LoadError, StandardError => e
          say_error(e.backtrace.first(5).join("\n")) if options[:verbose]
          raise Thor::Error, "Error executing command: #{e.message}"
        end
      end
    end
  end
end
