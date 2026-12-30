# frozen_string_literal: true

require_relative 'base'
require_relative '../price_memo'
require 'csv'

module SQA
  module CLI
    module Commands
      # Screen command - the stocks in sqa.db whose latest bar meets a condition.
      #
      # A thin front for SQA::Screener: the condition is an SQLite expression
      # over prices and TA-Lib indicators named in it. Reads only
      # SQA::Store.market (never downloads; run `sqa refresh` first).
      class Screen < Base
        DEFAULTS = {
          condition: nil, order: nil, limit: nil, columns: nil, tickers: nil, as_of: nil, bars: nil, stale: false,
          named: nil, all: false, list: false, save: nil, description: nil, replace: false, file: nil, csv: nil
        }.freeze
        OPTION_TYPES = { limit: :integer, bars: :integer, columns: :list, tickers: :downcase_list }.freeze

        NOTHING_TO_SCREEN = "give a condition in quotes, --order, --named NAME or --list (see 'sqa help screen')"
        ALL_TAKES_NO_SCREEN = '--all runs every saved screen: leave out the condition, --named and --save'
        NO_VALUE          = '—'

        # One saved screen as --all ran it: its name, its screener and the rows found.
        SavedRun = Data.define(:name, :screen, :rows)

        DESCRIPTION = <<~TEXT
          List the stocks in sqa.db whose latest stored day meets a condition.

          The condition is an SQLite expression over prices and TA-Lib
          indicators. Name an indicator, then its settings:

            rsi_14              RSI over 14 days
            close_prev          yesterday's close (close_prev5: five days back)
            sma_20_volume       20-day average of the volume
            bbands_20_2_upper   one output of an indicator that has several

          Only stocks already in sqa.db are screened, and nothing is
          downloaded: run `sqa refresh` first. Stocks whose newest price is
          older than the newest in the store are left out unless --stale is given.

          A screen can be saved under a name (--save) in the screens file,
          ~/.config/sqa/screens.yml unless SQA_SCREENS_FILE or --file says
          otherwise, and run again by that name (--named). --all runs every
          saved screen, one table each.

          Educational use only: a screen finds stocks whose numbers match,
          and says nothing about what a stock will do next.

          Examples:
            sqa screen 'rsi_14 < 30 AND close > sma_200' -o rsi_14
            sqa screen 'close > sma_50 AND sma_50 > sma_200' -c 'rsi_14 atr_14' -n 20
            sqa screen -o 'roc_1 DESC' -n 10                 # no condition: top gainers
            sqa screen 'rsi_14 > 70' --tickers ko,ibm,msft --as-of 2026-12-01
            sqa screen 'rsi_14 < 30' --save oversold --description 'RSI under 30'
            sqa screen --named oversold -n 5
            sqa screen --all                                 # every saved screen
            sqa screen --list
        TEXT

        # Takes one options hash like every command. Two extra keys exist for
        # tests and embedding: :engine (anything shaped like SQA::Screener;
        # default SQA::Screener) and :store (the market store --all reads;
        # default SQA::Store.market).
        #
        # @param options [Hash] Parsed options
        def initialize(options = {})
          given   = options.to_h.transform_keys(&:to_sym)
          @engine = given.delete(:engine)
          @store  = given.delete(:store)
          super(given)
        end

        def execute
          return print_library if options[:list]
          return run_all if options[:all]

          screen = screener
          rows   = screen.run
          print_report("Screen: #{screen.where || 'every stock'}", screen, rows)
          save_screen(screen)
          save_csv(screen, rows)
        end

        # The screener the options ask for: a named screen with any options
        # given laid over it, or one built from the condition.
        #
        # @return [SQA::Screener] not yet run
        # @raise [ArgumentError] when there is neither a condition, an order nor a name
        def screener
          name = options[:named]
          return engine.named(name, **library_path, **settings) if name
          raise ArgumentError, NOTHING_TO_SCREEN unless condition || options[:order]

          engine.new(condition, **settings.except(:where))
        end

        # Runs every screen in the screens file, each over the same stocks, and
        # prints one table each. Options given (--limit, --tickers, --as-of, ...)
        # are laid over every screen, as with --named. Each stock's prices are
        # read once and shared by the screens. A screen that fails is reported
        # and the rest still run.
        #
        # @raise [ArgumentError] when a condition, --named or --save came with
        #   --all, or after the last screen when any screen failed
        def run_all
          raise ArgumentError, ALL_TAKES_NO_SCREEN if condition || options[:named] || options[:save]

          saved = library.screens.values
          return puts("No screens saved in #{library.path}.") if saved.empty?

          runs = saved.filter_map { run_saved(it) }
          finish_all(runs)
          failed = saved.map(&:name) - runs.map(&:name)
          raise ArgumentError, "could not run: #{failed.join(', ')}" unless failed.empty?
        end

        # @param runs [Array<SavedRun>] the screens that ran
        # @return [String] the line under the last table
        def self.tally(runs)
          total = runs.size
          "#{total} #{total == 1 ? 'screen' : 'screens'} run, #{runs.count { it.rows.any? }} with matches"
        end

        # Every run's rows as one table: the screen's name first, then each
        # column any screen has (empty where a screen lacks it).
        #
        # @param runs [Array<SavedRun>]
        # @return [Array<Array>] the header row, then the rows unformatted
        def self.csv_table(runs)
          names = runs.flat_map { it.screen.names }.uniq
          [['screen'] + names] + runs.flat_map { |run| run.rows.map { [run.name] + it.values_at(*names) } }
        end

        # @return [String, nil] the condition, or nil when none (or only blanks) was given
        def condition
          text = options[:condition].to_s.strip
          text unless text.empty?
        end

        # The screener keywords the options give; an option left out is left
        # out, so it does not replace what a named screen saved.
        #
        # @return [Hash{Symbol => Object}]
        def settings
          { where: condition, order: options[:order], limit: options[:limit], columns: options[:columns],
            **universe }.compact
        end

        # @return [Hash{Symbol => Object}] which tickers and bars to screen
        def universe
          { tickers: options[:tickers], as_of: options[:as_of], bars: options[:bars],
            stale: (:keep if options[:stale]) }.compact
        end

        # @param names [Array<String>] the screener's column names
        # @return [Array<String>] the columns shown: the date only with --stale,
        #   when the rows may not share one
        def shown(names) = options[:stale] ? names : names - ['timestamp']

        # @param names [Array<String>] the columns shown
        # @param rows [Array<Hash>] the screener's rows
        # @return [Array<Array<String>>] the table's cells
        def display_rows(names, rows) = rows.map { display_row(names, it) }

        # @param names [Array<String>] the columns shown
        # @param row [Hash] one of the screener's rows
        # @return [Array<String>] its cells, the ticker in capitals
        def display_row(names, row)
          cells = row.merge('ticker' => row['ticker'].to_s.upcase).values_at(*names)
          cells.map { self.class.cell(it) }
        end

        # One value as the table shows it.
        #
        # @param value [Object]
        # @return [String]
        def self.cell(value)
          return NO_VALUE if value.nil?
          return value.to_s unless value.is_a?(Float)

          format(value.abs < 1 ? '%.4f' : '%.2f', value)
        end

        private

        def engine = @engine || SQA::Screener

        def library_path
          file = options[:file]
          file ? { path: file } : {}
        end

        def shared_prices = @shared_prices ||= PriceMemo.new(@store || SQA::Store.market)

        def library = @library ||= engine::Library.new(*[options[:file]].compact)

        # Runs one saved screen and prints its table.
        #
        # @param entry [#name, #description] the screen as the library holds it
        # @return [SavedRun, nil] nil when the screen could not be run
        def run_saved(entry)
          name   = entry.name
          screen = engine.named(name, **library_path, **settings, store: shared_prices)
          rows   = screen.run
          print_report([name, entry.description].compact.join(': '), screen, rows)
          SavedRun.new(name:, screen:, rows:)
        rescue ArgumentError => e
          print_header name
          puts "Could not run: #{e.message}"
        end

        # The line under --all's last table, then its CSV when one was asked for.
        def finish_all(runs)
          puts "\n#{self.class.tally(runs)}"
          path = options[:csv]
          return unless path

          CSV.open(path, 'w') { |csv| self.class.csv_table(runs).each { csv << it } }
          puts "\nData saved to #{path}"
        end

        def print_report(title, screen, rows)
          print_header title
          return puts('No stock meets the condition.') if rows.empty?

          names = shown(screen.names)
          Style.print_table(names, display_rows(names, rows), align: [:left] + Array.new(names.size - 1, :right))
          puts "\n#{count(rows.size)} as of #{rows.map { it['timestamp'] }.max}"
        end

        def count(size) = "#{size} #{size == 1 ? 'stock' : 'stocks'}"

        def print_library
          screens = library.screens.values
          print_header "Named screens in #{library.path}"
          return puts('No screens saved.') if screens.empty?

          Style.print_table(%w[Name Description Condition], screens.map { [it.name, it.description.to_s, it.where.to_s] })
        end

        def save_screen(screen)
          name = options[:save]
          return unless name

          screen.save(name, description: options[:description], replace: options[:replace], **library_path)
          puts "\nSaved screen #{name} to #{options[:file] || engine::Library.default_path}"
        rescue ArgumentError => e
          # The library names its own keyword; say the command's option instead.
          raise ArgumentError, e.message.sub('pass replace: true', 'add --replace')
        end

        def save_csv(screen, rows)
          path = options[:csv]
          return unless path

          names = screen.names
          CSV.open(path, 'w') do |csv|
            csv << names
            rows.each { csv << it.values_at(*names) }
          end
          puts "\nData saved to #{path}"
        end
      end
    end
  end
end
