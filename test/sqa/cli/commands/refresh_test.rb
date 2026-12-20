# frozen_string_literal: true

require 'test_helper'
require 'sqa'

module SQA
  module CLI
    module Commands
      class RefreshTest < Minitest::Test
        # Stands in for SQA::Store::Market so the tests never touch sqa.db:
        # ticker => sorted list of bar dates.
        class FakeMarket
          attr_reader :bars

          def initialize(bars) = @bars = bars

          def stock_tickers = bars.keys.sort

          def last_price_date(ticker) = bars.fetch(ticker, []).last

          def price_count(ticker) = bars.fetch(ticker, []).size
        end

        # Stands in for SQA::Stock: "downloading" appends the dates queued for
        # a ticker, and a ticker queued with an exception raises it instead.
        class FakeStock
          class << self
            attr_accessor :market, :queued, :built
          end

          def initialize(ticker:)
            self.class.built << ticker
            update = self.class.queued.fetch(ticker, [])
            raise update if update.is_a?(Exception)

            (self.class.market.bars[ticker] ||= []).concat(update)
          end
        end

        def setup
          @market           = FakeMarket.new('aapl' => %w[2026-12-15 2026-12-16], 'spy' => %w[2026-12-18])
          FakeStock.market  = @market
          FakeStock.queued  = {}
          FakeStock.built   = []
        end

        def command(**) = Refresh.new(market: @market, stock_class: FakeStock, **)

        def test_defaults_to_no_named_tickers
          assert_empty Refresh.new.options[:tickers]
        end

        def test_tickers_accept_commas_and_any_case_once_each
          assert_equal %w[nvda amd], command(tickers: ['NVDA,amd', 'nvda']).tickers
        end

        def test_no_tickers_means_every_stored_stock
          assert_equal %w[aapl spy], command.tickers
        end

        def test_refresh_one_counts_new_bars
          FakeStock.queued = { 'aapl' => %w[2026-12-17 2026-12-18] }
          outcome = command.refresh_one('aapl')

          assert_equal '2026-12-16', outcome.before_date
          assert_equal '2026-12-18', outcome.after_date
          assert_equal 2, outcome.added
          assert_equal '2026-12-16 -> 2026-12-18 (+2 bars)', outcome.summary
        end

        def test_refresh_one_reports_an_already_current_ticker
          assert_equal 'up to date (2026-12-18)', command.refresh_one('spy').summary
        end

        def test_refresh_one_reports_a_first_download
          FakeStock.queued = { 'nvda' => %w[2026-12-17 2026-12-18] }

          assert_equal 'downloaded 2 bars through 2026-12-18', command.refresh_one('nvda').summary
        end

        def test_refresh_one_turns_a_failure_into_a_skip
          FakeStock.queued = { 'aapl' => SQA::DataFetchError.new('rate limited') }
          outcome = command.refresh_one('aapl')

          assert_equal 0, outcome.added
          assert_equal 'skipped (SQA::DataFetchError: rate limited)', outcome.summary
        end

        def test_execute_refreshes_every_stored_stock_and_keeps_going_after_a_failure
          FakeStock.queued = { 'aapl' => RuntimeError.new('boom'), 'spy' => %w[2026-12-19] }
          outcomes = nil
          out = capture_io { outcomes = command.execute }.first

          assert_equal %w[aapl spy], FakeStock.built
          assert_equal [0, 1], outcomes.map(&:added)
          assert_match(/Refreshing 2 tickers/, out)
          assert_match(/AAPL  skipped \(RuntimeError: boom\)/, out)
          assert_match(/SPY   2026-12-18 -> 2026-12-19 \(\+1 bars\)/, out)
        end

        def test_execute_with_an_empty_store_says_what_to_do
          out = capture_io { Refresh.new(market: FakeMarket.new({}), stock_class: FakeStock).execute }.first

          assert_match(/No stocks in sqa.db yet/, out)
          assert_empty FakeStock.built
        end
      end
    end
  end
end
