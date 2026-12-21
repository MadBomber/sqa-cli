# frozen_string_literal: true

require 'test_helper'
require 'csv'
require 'date'
require 'tmpdir'

module SQA
  module CLI
    module Commands
      class MoversTest < Minitest::Test
        Mover = SQA::CLI::Mover

        # Stands in for SQA::Store::Market so the tests never touch sqa.db.
        # Each ticker gets 100 trading days ending on its last date, closes
        # growing by a fixed daily percentage, volume 1,000 except the last day.
        class FakeMarket
          SERIES = {
            'up'    => { daily: 1.0, last_volume: 3_000, last: '2026-12-18' },
            'flat'  => { daily: 0.0, last_volume: 1_000, last: '2026-12-18' },
            'down'  => { daily: -1.0, last_volume: 1_000, last: '2026-12-18' },
            'old'   => { daily: 5.0, last_volume: 1_000, last: '2026-12-10' }
          }.freeze

          attr_reader :start_dates

          def initialize = @start_dates = []

          def stock_tickers = SERIES.keys

          def stock(ticker) = { 'name' => "#{ticker.capitalize} Inc." }

          def prices(ticker, from: nil)
            @start_dates << from
            spec = SERIES.fetch(ticker)
            MoversTest.rows(100, daily: spec[:daily], last_volume: spec[:last_volume], last: spec[:last])
          end
        end

        def self.rows(count, daily:, last_volume:, last:)
          last_day = Date.parse(last)
          Array.new(count) do |index|
            { 'timestamp' => (last_day - (count - 1 - index)).to_s,
              'close_price' => 100.0 * ((1 + (daily / 100))**index), 'adj_close_price' => nil,
              'volume' => index == count - 1 ? last_volume : 1_000 }
          end
        end

        def movers(**) = Movers.new(market: FakeMarket.new, today: Date.new(2026, 12, 20), **)

        # TTY::Table measures the real terminal, so capture at the file descriptor.
        def output_of(command) = capture_subprocess_io { command.execute }.first

        def test_defaults
          options = Movers.new.options

          assert_equal '1w', options[:period]
          assert_equal 10, options[:top]
          assert_nil options[:min_volume]
        end

        def test_unknown_period_is_refused
          error = assert_raises(ArgumentError) { Movers.new(period: '2w') }

          assert_match(/1d, 1w, 1m, 3m, 6m, 1y/, error.message)
        end

        def test_change_counts_trading_days_back
          closes = [100.0, 110.0, 121.0]

          assert_in_delta 10.0, Mover.change(closes, 1)
          assert_in_delta 21.0, Mover.change(closes, 2)
          assert_nil Mover.change(closes, 3)
          assert_nil Mover.change([0.0, 5.0], 1)
        end

        def test_volume_ratio_compares_last_day_with_prior_average
          assert_in_delta 3.0, Mover.volume_ratio(Array.new(20, 1_000) + [3_000])
          assert_in_delta 2.0, Mover.volume_ratio([500, 1_500, 2_000])
          assert_nil Mover.volume_ratio([1_000])
          assert_nil Mover.volume_ratio([0, 0, 5])
        end

        def test_from_rows_prefers_adjusted_close
          rows = [{ 'timestamp' => '2026-12-17', 'close_price' => 10.0, 'adj_close_price' => 5.0, 'volume' => 1 },
                  { 'timestamp' => '2026-12-18', 'close_price' => 11.0, 'adj_close_price' => 6.0, 'volume' => 2 }]
          mover = Mover.from_rows('ibm', rows, name: 'IBM Corp')

          assert_equal 'IBM', mover.ticker
          assert_equal '2026-12-18', mover.date
          assert_in_delta 20.0, mover.change_for('1d')
          assert_nil mover.change_for('1w')
          assert_nil Mover.from_rows('ibm', rows.first(1))
        end

        def test_columns_add_the_ranking_period_when_not_shown
          assert_equal %w[1d 1w 1m 3m], movers.columns
          assert_equal %w[1d 1w 1m 3m 1y], movers(period: '1y').columns
        end

        def test_split_current_sets_aside_stale_stocks
          current, stale = Mover.split_current(movers.movers)

          assert_equal %w[DOWN FLAT UP], current.map(&:ticker).sort
          assert_equal ['OLD'], stale.map(&:ticker)
        end

        def test_boards_rank_gainers_and_losers_without_flat_stocks
          command = movers
          board   = command.boards(Mover.split_current(command.movers).first)

          assert_equal ['UP'], board['Gainers'].map(&:ticker)
          assert_equal ['DOWN'], board['Losers'].map(&:ticker)
        end

        def test_gainers_or_losers_alone
          current = Mover.split_current(movers.movers).first

          assert_equal ['Gainers'], movers(gainers: true).boards(current).keys
          assert_equal ['Losers'], movers(losers: true).boards(current).keys
        end

        def test_min_volume_keeps_only_heavy_trading
          current = Mover.split_current(movers.movers).first

          assert_equal ['UP'], movers(min_volume: 2.0).rank(current).map(&:ticker)
        end

        def test_history_read_covers_the_longest_period_shown
          market = FakeMarket.new
          Movers.new(market:, today: Date.new(2026, 12, 20), period: '1y').movers

          assert_operator market.start_dates.first, :<=, Date.new(2026, 12, 20) - 365
        end

        def test_execute_prints_boards_and_stale_note
          out = output_of(movers)

          assert_match(/Movers over 1w as of 2026-12-18 \(3 stocks\)/, out)
          assert_match(/Gainers \(ranked by 1w\)/, out)
          assert_match(/│ 1 │ UP /, out)
          assert_match(/1 stock\(s\) left out with older prices: OLD/, out)
        end

        def test_execute_with_empty_store
          market = FakeMarket.new
          market.define_singleton_method(:stock_tickers) { [] }

          assert_match(/No stock prices found/, output_of(Movers.new(market:)))
        end

        def test_csv_holds_both_boards
          Dir.mktmpdir do |dir|
            path = File.join(dir, 'movers.csv')
            output_of(movers(csv: path))
            rows = CSV.read(path, headers: true)

            assert_equal(%w[gainers losers], rows.map { it['board'] })
            assert_equal 'Up Inc.', rows.first['name']
            assert_includes rows.headers, 'change_3m'
          end
        end
      end
    end
  end
end
