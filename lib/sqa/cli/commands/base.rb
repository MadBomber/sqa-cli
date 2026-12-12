# frozen_string_literal: true

require_relative '../style'

module SQA
  module CLI
    module Commands
      # Base class for the objects that carry out a CLI command.
      #
      # Parsing, help and dispatch belong to {SQA::CLI::App} (Thor). A command
      # is handed the parsed options and does the work in {#execute}, so it can
      # be built and run directly — in a test, or from other Ruby code:
      #
      #   SQA::CLI::Commands::Show.new(ticker: "msft", timeframe: 10).execute
      #
      # Subclasses declare two constants:
      #
      # - `DEFAULTS` — option name => default value. {SQA::CLI::App} reads the
      #   same hash for its Thor `default:`s, so a default is stated once.
      # - `OPTION_TYPES` — option name => one of {COERCIONS}' keys, for values
      #   Thor's own types cannot fully shape (a Float that must stay a Float
      #   when typed as "5000", a list that may arrive comma-separated).
      class Base
        # Options every command accepts.
        RULE_WIDTH   = 70
        DEFAULTS     = { ticker: 'AAPL', verbose: false }.freeze
        OPTION_TYPES = { ticker: :upcase }.freeze

        # Splits list values on commas, so both `--tickers AAPL MSFT` (Thor's
        # array syntax) and `--tickers AAPL,MSFT` work.
        LIST = ->(value) { Array(value).flat_map { |item| item.to_s.split(',') }.map(&:strip).reject(&:empty?) }

        COERCIONS = {
          float:         ->(value) { Float(value) },
          integer:       ->(value) { Integer(value) },
          upcase:        ->(value) { value.to_s.upcase },
          list:          LIST,
          upcase_list:   ->(value) { LIST.call(value).map(&:upcase) },
          downcase_list: ->(value) { LIST.call(value).map(&:downcase) }
        }.freeze

        class << self
          # @return [Hash{Symbol => Object}] Base defaults overlaid with the subclass's own
          def defaults = Base::DEFAULTS.merge(self::DEFAULTS)

          # @return [Hash{Symbol => Symbol}] Base option types overlaid with the subclass's own
          def option_types = Base::OPTION_TYPES.merge(self::OPTION_TYPES)

          # Whether the command needs the `sqa` gem loaded before it runs.
          #
          # @return [Boolean]
          def uses_sqa? = true

          # Shapes one option value. nil passes through untouched.
          #
          # @param value [Object]
          # @param type [Symbol, nil] A key of {COERCIONS}, or nil for no change
          # @return [Object]
          def coerce(value, type)
            return value if value.nil? || type.nil?

            COERCIONS.fetch(type).call(value)
          end

          # Defaults, overlaid with the given options, each shaped by its type.
          #
          # @param given [Hash] Options keyed by String or Symbol (Thor's hash works as is)
          # @return [Hash{Symbol => Object}]
          def normalize(given)
            types  = option_types
            merged = defaults.merge(given.to_h.transform_keys(&:to_sym).compact)

            merged.to_h { |name, value| [name, coerce(value, types[name])] }
          end
        end

        # @return [Hash{Symbol => Object}] Normalized options
        attr_reader :options

        # @param options [Hash] Parsed options; anything missing takes its default
        def initialize(options = {})
          @options = self.class.normalize(options)
        end

        def execute
          raise NotImplementedError, 'Subclass must implement #execute'
        end

        private

        def print_header(text)
          rule = Style.heading('━' * RULE_WIDTH)
          puts "\n#{rule}\n  #{Style.heading(text)}\n#{rule}\n\n"
        end

        def print_section(text)
          tail = '━' * [RULE_WIDTH - text.size - 4, 4].max
          puts "\n#{Style.heading("━━ #{text} #{tail}")}\n\n"
        end

        def load_stock
          SQA::Stock.new(ticker: @options[:ticker])
        rescue StandardError => e
          puts "Error loading stock data: #{e.message}"
          puts e.backtrace if @options[:verbose]
          exit 1
        end

        def print_results(results)
          puts "\nBacktest Results:"
          print_return_metrics(results)
          print_risk_metrics(results)
        end

        def print_return_metrics(results)
          puts "  Total Return: #{results.total_return.round(2)}%"
          puts "  Annualized Return: #{results.annualized_return.round(2)}%"
          puts "  Sharpe Ratio: #{results.sharpe_ratio.round(2)}"
        end

        def print_risk_metrics(results)
          puts "  Max Drawdown: #{results.max_drawdown.round(2)}%"
          puts "  Win Rate: #{results.win_rate.round(2)}%"
          puts "  Total Trades: #{results.total_trades}"
          puts "  Profit Factor: #{results.profit_factor.round(2)}"
        end
      end
    end
  end
end
