# frozen_string_literal: true

require 'test_helper'
require 'csv'
require 'tmpdir'

module SQA
  module CLI
    module Commands
      class ScreenTest < Minitest::Test
        ROWS = [
          { 'ticker' => 'ko',  'timestamp' => '2026-12-18', 'close' => 61.5,  'rsi_14' => 24.123 },
          { 'ticker' => 'ibm', 'timestamp' => '2026-12-18', 'close' => 240.0, 'rsi_14' => nil }
        ].freeze

        # Stands in for an SQA::Screener: remembers how it was built and
        # answers with the rows it was given.
        class FakeScreener
          attr_reader :where, :settings, :saved

          def initialize(where, settings, rows)
            @where    = where
            @settings = settings
            @rows     = rows
          end

          def names = %w[ticker timestamp close rsi_14]

          def run = @rows

          def save(name, **keywords)
            raise ArgumentError, "a screen named #{name} is already there; pass replace: true to replace it" if name == 'taken'

            @saved = [name, keywords]
          end
        end

        # Stands in for the SQA::Screener class (the command reaches its
        # Library through it), so the tests never load sqa or touch sqa.db.
        class FakeEngine
          SavedScreen = Struct.new(:name, :description, :where)

          class << self
            attr_reader :built, :named_call, :named_calls
            attr_accessor :rows

            def reset
              @rows = ROWS
              @built = @named_call = nil
              @named_calls = []
            end

            def new(where = nil, **settings) = @built = FakeScreener.new(where, settings, rows)

            def named(name, **settings)
              raise ArgumentError, 'no such column: rsi_x' if name == 'broken'

              @named_calls << name
              @named_call = [name, settings]
              @built      = FakeScreener.new("saved #{name}", settings, rows)
            end
          end

          # The library the fake engine lists: built with the --file path, or nothing.
          class Library
            def self.default_path = '/home/screens.yml'

            attr_reader :path

            def initialize(path = self.class.default_path) = @path = path

            def screens
              return {} if path.to_s.include?('empty')

              saved = { 'oversold' => SavedScreen.new('oversold', 'RSI under 30', 'rsi_14 < 30'),
                        'gainers'  => SavedScreen.new('gainers', nil, nil) }
              return saved unless path.to_s.include?('broken')

              saved.merge('broken' => SavedScreen.new('broken', 'Mistyped', 'rsi_x < 30'))
            end
          end
        end

        def setup
          @engine = FakeEngine
          @engine.reset
        end

        def screen(**) = Screen.new(engine: @engine, store: :the_store, **)

        # TTY::Table measures the real terminal, so capture at the file descriptor.
        def output_of(command) = capture_subprocess_io { command.execute }.first

        def test_defaults
          options = Screen.new.options

          assert_nil options[:condition]
          assert_nil options[:limit]
          refute options[:stale]
          refute options[:list]
        end

        def test_option_values_are_shaped
          options = Screen.new(limit: '5', bars: 250.0, columns: 'rsi_14,atr_14', tickers: 'KO, IBM').options

          assert_equal 5, options[:limit]
          assert_equal 250, options[:bars]
          assert_equal %w[rsi_14 atr_14], options[:columns]
          assert_equal %w[ko ibm], options[:tickers]
        end

        def test_a_blank_condition_is_no_condition
          assert_nil screen(condition: '   ').condition
          assert_equal 'rsi_14 < 30', screen(condition: ' rsi_14 < 30 ').condition
        end

        def test_settings_hold_only_what_was_given
          assert_empty screen.settings
          assert_equal({ where: 'close > 5', limit: 3 }, screen(condition: 'close > 5', limit: 3).settings)
        end

        def test_universe_keeps_stale_stocks_only_when_asked
          assert_empty screen.universe
          assert_equal({ tickers: %w[ko], as_of: '2026-12-01', bars: 100, stale: :keep },
                       screen(tickers: 'KO', as_of: '2026-12-01', bars: 100, stale: true).universe)
        end

        def test_screener_is_built_from_the_condition_and_options
          built = screen(condition: 'rsi_14 < 30', order: 'rsi_14', columns: 'atr_14').screener

          assert_equal 'rsi_14 < 30', built.where
          assert_equal({ order: 'rsi_14', columns: %w[atr_14] }, built.settings)
        end

        def test_an_order_alone_is_enough
          built = screen(order: 'roc_1 DESC', limit: 10).screener

          assert_nil built.where
          assert_equal({ order: 'roc_1 DESC', limit: 10 }, built.settings)
        end

        def test_nothing_to_screen_is_refused
          error = assert_raises(ArgumentError) { screen.screener }

          assert_match(/condition in quotes/, error.message)
        end

        def test_a_named_screen_takes_the_options_given_as_overrides
          screen(named: 'oversold', limit: 5, file: 'mine.yml').screener

          assert_equal ['oversold', { path: 'mine.yml', limit: 5 }], @engine.named_call
        end

        def test_a_named_screen_without_options_overrides_nothing
          screen(named: 'oversold').screener

          assert_equal ['oversold', {}], @engine.named_call
        end

        def test_cells
          assert_equal '61.50', Screen.cell(61.5)
          assert_equal '0.0123', Screen.cell(0.01234)
          assert_equal '-0.5000', Screen.cell(-0.5)
          assert_equal '1200', Screen.cell(1200)
          assert_equal '2026-12-18', Screen.cell('2026-12-18')
          assert_equal Screen::NO_VALUE, Screen.cell(nil)
        end

        def test_the_date_column_shows_only_with_stale
          names = %w[ticker timestamp close]

          assert_equal %w[ticker close], screen.shown(names)
          assert_equal names, screen(stale: true).shown(names)
        end

        def test_display_rows
          assert_equal [%w[KO 61.50 24.12], ['IBM', '240.00', Screen::NO_VALUE]],
                       screen.display_rows(%w[ticker close rsi_14], ROWS)
        end

        def test_report_lists_the_matches
          out = output_of(screen(condition: 'rsi_14 < 30'))

          assert_match(/Screen: rsi_14 < 30/, out)
          assert_match(/KO.*61\.50.*24\.12/, out)
          assert_match(/2 stocks as of 2026-12-18/, out)
          refute_match(/timestamp/, out)
        end

        def test_report_counts_one_stock
          @engine.rows = ROWS.first(1)

          assert_match(/1 stock as of/, output_of(screen(condition: 'close > 5')))
        end

        def test_report_with_no_condition_and_no_matches
          @engine.rows = []
          out = output_of(screen(order: 'close'))

          assert_match(/Screen: every stock/, out)
          assert_match(/No stock meets the condition/, out)
        end

        def test_list_shows_the_saved_screens
          out = output_of(screen(list: true))

          assert_match(%r{Named screens in /home/screens\.yml}, out)
          assert_match(/oversold.*RSI under 30.*rsi_14 < 30/, out)
          assert_match(/gainers/, out)
          assert_nil @engine.built
        end

        def test_list_reads_the_file_given
          out = output_of(screen(list: true, file: 'empty.yml'))

          assert_match(/Named screens in empty\.yml/, out)
          assert_match(/No screens saved/, out)
        end

        def test_save_writes_the_screen_after_running_it
          out = output_of(screen(condition: 'rsi_14 < 30', save: 'oversold', description: 'RSI under 30', replace: true))

          assert_equal ['oversold', { description: 'RSI under 30', replace: true }], @engine.built.saved
          assert_match(%r{Saved screen oversold to /home/screens\.yml}, out)
        end

        def test_save_goes_to_the_file_given
          out = output_of(screen(condition: 'rsi_14 < 30', save: 'oversold', file: 'mine.yml'))

          assert_equal 'mine.yml', @engine.built.saved.last[:path]
          assert_match(/Saved screen oversold to mine\.yml/, out)
        end

        def test_a_taken_name_points_at_the_replace_option
          error = assert_raises(ArgumentError) { output_of(screen(condition: 'rsi_14 < 30', save: 'taken')) }

          assert_match(/already there; add --replace to replace it/, error.message)
        end

        def test_nothing_is_saved_unless_asked
          output_of(screen(condition: 'rsi_14 < 30'))

          assert_nil @engine.built.saved
        end

        def test_all_runs_every_saved_screen
          out = output_of(screen(all: true))

          assert_equal %w[oversold gainers], @engine.named_calls
          assert_match(/oversold: RSI under 30/, out)
          assert_match(/^\s*gainers\s*$/, out)
          assert_equal 2, out.scan(/KO.*61\.50.*24\.12/).size
          assert_match(/2 screens run, 2 with matches/, out)
        end

        def test_all_lays_the_options_over_every_screen_and_shares_the_prices
          output_of(screen(all: true, limit: 5, tickers: 'KO', file: 'mine.yml'))
          name, settings = @engine.named_call

          assert_equal 'gainers', name
          assert_equal({ path: 'mine.yml', limit: 5, tickers: %w[ko] }, settings.except(:store))
          assert_instance_of SQA::CLI::PriceMemo, settings[:store]
        end

        def test_all_counts_the_screens_with_no_match
          @engine.rows = []
          out = output_of(screen(all: true))

          assert_equal 2, out.scan('No stock meets the condition').size
          assert_match(/2 screens run, 0 with matches/, out)
        end

        def test_all_with_no_saved_screens
          out = output_of(screen(all: true, file: 'empty.yml'))

          assert_match(/No screens saved in empty\.yml/, out)
          assert_empty @engine.named_calls
        end

        def test_all_refuses_a_condition_a_name_and_a_save
          [{ condition: 'close > 5' }, { named: 'oversold' }, { save: 'mine' }].each do |extra|
            error = assert_raises(ArgumentError) { screen(all: true, **extra).execute }

            assert_match(/--all runs every saved screen/, error.message)
          end
        end

        def test_all_runs_the_rest_when_a_screen_fails_then_names_it
          error = nil
          out,  = capture_subprocess_io do
            error = assert_raises(ArgumentError) { screen(all: true, file: 'broken.yml').execute }
          end

          assert_equal %w[oversold gainers], @engine.named_calls
          assert_match(/Could not run: no such column: rsi_x/, out)
          assert_match(/2 screens run, 2 with matches/, out)
          assert_equal 'could not run: broken', error.message
        end

        def test_tally_counts_one_screen
          run = Screen::SavedRun.new(name: 'oversold', screen: nil, rows: [])

          assert_equal '1 screen run, 0 with matches', Screen.tally([run])
        end

        def test_csv_table_puts_the_screen_first_and_joins_the_columns
          wide   = Struct.new(:names).new(%w[ticker close rsi_14])
          narrow = Struct.new(:names).new(%w[ticker close roc_1])
          runs   = [Screen::SavedRun.new(name: 'oversold', screen: wide, rows: [{ 'ticker' => 'ko', 'close' => 61.5, 'rsi_14' => 24.1 }]),
                    Screen::SavedRun.new(name: 'gainers', screen: narrow, rows: [{ 'ticker' => 'ibm', 'close' => 240.0, 'roc_1' => 3.2 }])]

          assert_equal [%w[screen ticker close rsi_14 roc_1], ['oversold', 'ko', 61.5, 24.1, nil], ['gainers', 'ibm', 240.0, nil, 3.2]],
                       Screen.csv_table(runs)
        end

        def test_all_saves_one_csv_for_every_screen
          Dir.mktmpdir do |dir|
            path = File.join(dir, 'screens.csv')
            output_of(screen(all: true, csv: path))
            table = CSV.read(path)

            assert_equal %w[screen ticker timestamp close rsi_14], table.first
            assert_equal %w[oversold oversold gainers gainers], table.drop(1).map(&:first)
          end
        end

        def test_csv_holds_every_column_unformatted
          Dir.mktmpdir do |dir|
            path = File.join(dir, 'screen.csv')
            out  = output_of(screen(condition: 'rsi_14 < 30', csv: path))

            assert_match(/Data saved to #{Regexp.escape(path)}/, out)
            assert_equal [%w[ticker timestamp close rsi_14], %w[ko 2026-12-18 61.5 24.123], ['ibm', '2026-12-18', '240.0', nil]],
                         CSV.read(path)
          end
        end
      end
    end
  end
end
