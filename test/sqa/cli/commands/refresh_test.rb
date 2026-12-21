# frozen_string_literal: true

require 'test_helper'
require 'sqa'

module SQA
  module CLI
    module Commands
      class RefreshTest < Minitest::Test
        SESSION = Date.new(2026, 12, 18)

        # Stands in for SQA::Store::Market so the tests never touch sqa.db:
        # ticker => sorted list of bar dates.
        class FakeMarket
          attr_reader :bars, :checked

          def initialize(bars)
            @bars    = bars
            @checked = []
          end

          def stock_tickers = bars.keys.sort

          def last_price_date(ticker) = bars.fetch(ticker, []).last

          def price_count(ticker) = bars.fetch(ticker, []).size

          def save_prices(ticker, rows)
            dates = (bars.fetch(ticker, []) | rows.map { it['timestamp'] }).sort
            bars[ticker] = dates
          end

          def record_price_check(ticker) = checked << ticker
        end

        Frame = Struct.new(:rows) do
          def to_aofh = rows.map { { 'timestamp' => it } }
        end

        # Stands in for one price source: answers each ticker with the dates
        # scripted for it, or raises the exception scripted for it, and logs
        # every ticker it was asked about.
        class FakeSource
          attr_reader :asked, :batches

          def initialize(script = {}, error = nil)
            @script  = script
            @error   = error
            @asked   = []
            @batches = []
          end

          # Like SQA::DataFrame::Alpaca.recent_many: a frame for each scripted
          # ticker, nothing for the rest; raises error when given one.
          def recent_many(tickers, from_date:)
            batches << [tickers, from_date.to_s]
            raise @error if @error

            tickers.filter_map do |ticker|
              dates = @script[ticker]
              [ticker, Frame.new(dates.select { it > from_date.to_s })] if dates.is_a?(Array)
            end.to_h
          end

          def recent(ticker, from_date:)
            asked << ticker
            answer = @script.fetch(ticker, [])
            raise answer if answer.is_a?(Exception)

            Frame.new(answer.select { it > from_date.to_s })
          end
        end

        # Stands in for SQA::Stock on a first download.
        class FakeStock
          class << self
            attr_accessor :market, :queued, :built
          end

          def initialize(ticker:, source:)
            self.class.built << [ticker, source]
            update = self.class.queued.fetch(ticker, [])
            raise update if update.is_a?(Exception)

            self.class.market.bars[ticker] = update
          end
        end

        STALE = %w[2026-12-15 2026-12-16].freeze

        def setup
          @market          = FakeMarket.new('aapl' => STALE.dup, 'amd' => STALE.dup, 'ibm' => STALE.dup,
                                            'spy' => %w[2026-12-18])
          @alpaca          = FakeSource.new
          @yahoo           = FakeSource.new
          @fmp             = FakeSource.new
          @alpha           = FakeSource.new
          FakeStock.market = @market
          FakeStock.queued = {}
          FakeStock.built  = []
        end

        def command(**options)
          classes = { alpaca: @alpaca, yahoo_finance: @yahoo, fmp: @fmp, alpha_vantage: @alpha }
          Refresh.new({ market: @market, stock_class: FakeStock, session: SESSION,
                        sources: %w[yahoo_finance fmp alpha_vantage], source_classes: classes }.merge(options))
        end

        def limit_error = ApiError.new('FMP: Limit Reach . Please upgrade your plan')

        def run_quietly(cmd)
          outcomes = nil
          out = capture_io { outcomes = cmd.execute }.first
          [outcomes, out]
        end

        # --- options

        def test_defaults
          options = Refresh.new.options

          assert_empty options[:tickers]
          refute options[:rotate]
          assert_equal %w[alpaca yahoo_finance fmp alpha_vantage], options[:sources]
        end

        def test_the_passed_through_keys_are_not_options
          refute command.options.key?(:market)
        end

        def test_tickers_accept_commas_and_any_case_once_each
          assert_equal %w[nvda amd], command(tickers: ['NVDA,amd', 'nvda']).refresher.tickers
        end

        def test_by_default_the_refresh_batches_through_alpaca
          refresher = command.refresher

          assert_instance_of SQA::Refresh, refresher
          assert_equal 'alpaca in batches', refresher.via
        end

        def test_rotate_deals_to_the_named_sources
          refresher = command(rotate: true, sources: ['FMP,yahoo_finance']).refresher

          assert_instance_of SQA::Refresh::Rotating, refresher
          assert_equal %i[fmp yahoo_finance], refresher.sources
        end

        def test_an_unknown_source_is_refused
          error = assert_raises(ArgumentError) { command(rotate: true, sources: %w[fmp stooq]).execute }
          assert_match(/unknown source stooq/, error.message)
        end

        # --- the whole run

        def test_a_rotation_reports_each_ticker_each_drop_and_a_tally
          @yahoo = FakeSource.new('aapl' => limit_error)
          @fmp   = FakeSource.new('aapl' => %w[2026-12-18])
          outcomes, out = run_quietly(command(rotate: true))

          assert_equal 4, outcomes.size
          assert_match(/Refreshing 4 tickers via yahoo_finance, fmp, alpha_vantage in rotation/, out)
          assert_match(/-- dropping yahoo_finance from the rotation: FMP: Limit Reach/, out)
          assert_match(/AAPL  2026-12-16 -> 2026-12-18 \(\+1 bars\) via fmp/, out)
          assert_match(/SPY   current \(2026-12-18\)/, out)
          assert_match(/Sources still in the rotation: fmp, alpha_vantage\./, out)
        end

        def test_a_batch_run_reports_each_ticker_and_a_tally
          @alpaca = FakeSource.new('aapl' => %w[2026-12-17 2026-12-18], 'amd' => %w[2026-12-17])
          outcomes, out = run_quietly(command)

          assert_equal %i[updated updated no_new_bars current], outcomes.map(&:status)
          assert_match(/Refreshing 4 tickers via alpaca in batches/, out)
          assert_match(/AAPL  2026-12-16 -> 2026-12-18 \(\+2 bars\) via alpaca/, out)
          assert_match(/IBM   STALE since 2026-12-16: alpaca had no newer bars/, out)
          assert_equal 'updated 2, no new bars 1, current 1.', out.lines.last.strip
        end

        def test_one_named_ticker_is_singular
          _, out = run_quietly(command(tickers: %w[spy]))

          assert_match(/Refreshing 1 ticker via/, out)
        end

        def test_execute_with_an_empty_store_says_what_to_do
          out = capture_io { Refresh.new(market: FakeMarket.new({}), stock_class: FakeStock).execute }.first

          assert_match(/No stocks in sqa.db yet/, out)
        end
      end
    end
  end
end
