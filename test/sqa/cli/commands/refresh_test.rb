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

        def use_sources(yahoo: @yahoo, fmp: @fmp, alpha: @alpha)
          @yahoo = yahoo
          @fmp   = fmp
          @alpha = alpha
        end

        # The rotation tests deal to three sources unless told otherwise.
        ROTATION = %w[yahoo_finance fmp alpha_vantage].freeze

        def command(**options)
          classes = { alpaca: @alpaca, yahoo_finance: @yahoo, fmp: @fmp, alpha_vantage: @alpha }
          Refresh.new({ market: @market, stock_class: FakeStock, session: SESSION, sources: ROTATION,
                        source_classes: classes }.merge(options))
        end

        def limit_error = ApiError.new('FMP: Limit Reach . Please upgrade your plan')

        SYMBOL_402 = "FMP HTTP 402: Premium Query Parameter: 'Special Endpoint : This value set for 'symbol' is not available"

        def symbol_error = ApiError.new(SYMBOL_402)

        # --- options

        def test_defaults
          options = Refresh.new.options

          assert_empty options[:tickers]
          refute options[:rotate]
          assert_equal %w[alpaca yahoo_finance fmp alpha_vantage], options[:sources]
        end

        def test_tickers_accept_commas_and_any_case_once_each
          assert_equal %w[nvda amd], command(tickers: ['NVDA,amd', 'nvda']).tickers
        end

        def test_no_tickers_means_every_stored_stock
          assert_equal %w[aapl amd ibm spy], command.tickers
        end

        def test_sources_accept_a_comma_list
          assert_equal %i[fmp yahoo_finance], command(sources: ['FMP,yahoo_finance']).sources
        end

        def test_an_unknown_source_is_refused
          error = assert_raises(ArgumentError) { command(sources: %w[fmp stooq]) }
          assert_match(/unknown source stooq/, error.message)
        end

        # --- rotation through the sources

        def test_tickers_are_dealt_to_the_sources_in_turn
          refresher = command
          %w[aapl amd ibm].each { refresher.refresh_one(it) }

          assert_equal [%w[aapl], %w[amd], %w[ibm]], [@yahoo.asked, @fmp.asked, @alpha.asked]
        end

        def test_a_current_ticker_asks_no_one_and_keeps_the_rotation_where_it_was
          refresher = command
          outcome   = refresher.refresh_one('spy')
          refresher.refresh_one('aapl')

          assert_equal :current, outcome.status
          assert_equal 'current (2026-12-18)', outcome.summary
          assert_equal %w[aapl], @yahoo.asked
        end

        def test_new_bars_are_saved_and_the_check_recorded
          use_sources(yahoo: FakeSource.new('aapl' => %w[2026-12-16 2026-12-17 2026-12-18]))
          outcome = command.refresh_one('aapl')

          assert_equal :updated, outcome.status
          assert_equal 2, outcome.added
          assert_equal '2026-12-16 -> 2026-12-18 (+2 bars) via yahoo_finance', outcome.summary
          assert_equal %w[aapl], @market.checked
        end

        def test_an_answer_with_nothing_newer_is_reported_stale
          outcome = command.refresh_one('aapl')

          assert_equal :no_new_bars, outcome.status
          assert_equal 'STALE since 2026-12-16: yahoo_finance had no newer bars', outcome.summary
        end

        def test_a_ticker_one_source_cannot_serve_moves_on_without_dropping_it
          use_sources(fmp: FakeSource.new('amd' => symbol_error), alpha: FakeSource.new('amd' => %w[2026-12-17]))
          refresher = command
          refresher.refresh_one('aapl') # yahoo's turn
          outcome = refresher.refresh_one('amd')

          assert_equal :updated, outcome.status
          assert_equal :alpha_vantage, outcome.source
          assert_equal [:fmp], outcome.errors.map(&:first)
          assert_equal %i[yahoo_finance fmp alpha_vantage], refresher.live_sources
        end

        def test_a_quota_error_drops_the_source_for_the_rest_of_the_run
          use_sources(yahoo: FakeSource.new('aapl' => limit_error))
          refresher = command
          capture_io { refresher.refresh_one('aapl') }
          refresher.refresh_one('amd')
          refresher.refresh_one('ibm')

          assert_equal %i[fmp alpha_vantage], refresher.live_sources
          assert_equal %w[aapl], @yahoo.asked
          assert_equal %w[aapl amd], @fmp.asked # aapl fell through to fmp; amd is fmp's turn
          assert_equal %w[ibm], @alpha.asked
        end

        def test_every_source_failing_reports_each_error
          use_sources(yahoo: FakeSource.new('aapl' => symbol_error), fmp: FakeSource.new('aapl' => symbol_error),
                      alpha: FakeSource.new('aapl' => RuntimeError.new('boom')))
          outcome = command.refresh_one('aapl')

          assert_equal :failed, outcome.status
          assert_match(/\AFAILED, stale since 2026-12-16 -- yahoo_finance: FMP HTTP 402/, outcome.summary)
          assert_match(/alpha_vantage: boom\z/, outcome.summary)
        end

        def test_with_every_source_dropped_nothing_more_is_asked
          use_sources(fmp: FakeSource.new('aapl' => limit_error))
          refresher = command(sources: %w[fmp])
          capture_io { refresher.refresh_one('aapl') }
          outcome = refresher.refresh_one('amd')

          assert_equal :no_sources, outcome.status
          assert_equal 'STALE since 2026-12-16: no sources left', outcome.summary
          assert_equal %w[aapl], @fmp.asked
        end

        # --- first downloads

        def test_a_new_ticker_is_downloaded_with_stock_from_its_own_source_only
          FakeStock.queued = { 'nvda' => %w[2026-12-17 2026-12-18] }
          outcome = command.refresh_one('nvda')

          assert_equal [['nvda', :yahoo_finance]], FakeStock.built
          assert_equal 'downloaded 2 bars through 2026-12-18', outcome.summary
        end

        def test_a_failed_first_download_drops_no_source
          FakeStock.queued = { 'nope' => SQA::DataFetchError.new('every source failed -- yahoo: rate limit') }
          refresher = command
          outcome   = refresher.refresh_one('nope')

          assert_equal :failed, outcome.status
          assert_match(/\AFAILED, no prices yet -- yahoo_finance: every source failed/, outcome.summary)
          assert_equal 1, FakeStock.built.size
          assert_equal %i[yahoo_finance fmp alpha_vantage], refresher.live_sources
        end

        def test_a_new_ticker_with_no_sources_left_says_it_has_no_prices
          use_sources(fmp: FakeSource.new('aapl' => limit_error))
          refresher = command(sources: %w[fmp])
          capture_io { refresher.refresh_one('aapl') }

          assert_equal 'NO PRICES yet: no sources left', refresher.refresh_one('nvda').summary
          assert_empty FakeStock.built
        end

        # --- error sorting

        def test_quota_and_rate_limit_errors_are_source_wide
          assert Refresh.source_wide?(RateLimitError.new('Yahoo Finance HTTP 429 Too Many Requests'))
          assert Refresh.source_wide?(limit_error)
          assert Refresh.source_wide?(ApiError.new('Please consider spreading out your free API requests'))
          assert Refresh.source_wide?(ApiError.new('Thank you for using Alpha Vantage! This is a premium endpoint.'))
          assert Refresh.source_wide?(SQA::ConfigurationError.new('FMP API key not set'))
        end

        def test_symbol_level_errors_are_not_source_wide
          refute Refresh.source_wide?(symbol_error)
          refute Refresh.source_wide?(ApiError.new('FMP returned no rows for et'))
          refute Refresh.source_wide?(ApiError.new('Invalid API call. Please retry'))
        end

        def test_clip_squeezes_a_message_onto_one_short_line
          assert_equal 'a b', Refresh.clip("a\n   b")
          assert_equal 70, Refresh.clip('x' * 200).size
        end

        # --- the whole run

        def test_execute_reports_each_ticker_each_drop_and_a_tally
          use_sources(yahoo: FakeSource.new('aapl' => limit_error), fmp: FakeSource.new('aapl' => %w[2026-12-18]))
          outcomes = nil
          out = capture_io { outcomes = command(rotate: true).execute }.first

          assert_equal 4, outcomes.size
          assert_match(/Refreshing 4 tickers via yahoo_finance, fmp, alpha_vantage in rotation/, out)
          assert_match(/-- dropping yahoo_finance from the rotation: FMP: Limit Reach/, out)
          assert_match(/AAPL  2026-12-16 -> 2026-12-18 \(\+1 bars\) via fmp/, out)
          assert_match(/SPY   current \(2026-12-18\)/, out)
          assert_match(/Sources still in the rotation: fmp, alpha_vantage\./, out)
        end

        # --- the default run: Alpaca batches

        def test_by_default_stale_tickers_sharing_a_date_go_to_alpaca_in_one_call
          @alpaca = FakeSource.new('aapl' => %w[2026-12-17 2026-12-18], 'amd' => %w[2026-12-17])
          outcomes = nil
          out = capture_io { outcomes = command.execute }.first

          assert_equal [[%w[aapl amd ibm], '2026-12-16']], @alpaca.batches
          assert_equal %i[updated updated no_new_bars current], outcomes.map(&:status)
          assert_equal %w[aapl amd ibm], @market.checked
          assert_empty @yahoo.asked + @fmp.asked + @alpha.asked
          assert_match(/Refreshing 4 tickers via alpaca in batches/, out)
          assert_match(/AAPL  2026-12-16 -> 2026-12-18 \(\+2 bars\) via alpaca/, out)
          assert_match(/IBM   STALE since 2026-12-16: alpaca had no newer bars/, out)
          refute_match(/rotation/, out.lines.last)
        end

        def test_tickers_stale_since_different_days_get_a_call_each
          @market.bars['ibm'] = %w[2026-12-11]
          capture_io { command.execute }

          assert_equal [[%w[aapl amd], '2026-12-16'], [%w[ibm], '2026-12-11']], @alpaca.batches
        end

        def test_a_failed_batch_fails_each_of_its_tickers_with_the_error
          @alpaca  = FakeSource.new({}, RateLimitError.new('Alpaca HTTP 429 Too Many Requests'))
          outcomes = nil
          capture_io { outcomes = command.execute }

          assert_equal %i[failed failed failed current], outcomes.map(&:status)
          assert_match(/FAILED, stale since 2026-12-16 -- alpaca: Alpaca HTTP 429/, outcomes.first.summary)
          assert_empty @market.checked
        end

        def test_by_default_a_new_ticker_is_downloaded_from_alpaca
          FakeStock.queued = { 'nvda' => %w[2026-12-17 2026-12-18] }
          outcomes = nil
          capture_io { outcomes = command(tickers: %w[nvda aapl]).execute }

          assert_equal [['nvda', :alpaca]], FakeStock.built
          assert_equal %w[nvda aapl], outcomes.map(&:ticker)
          assert_equal :downloaded, outcomes.first.status
        end

        def test_a_missing_adapter_names_the_sqa_version_and_the_fix
          error = assert_raises(SQA::ConfigurationError) { Refresh.adapter(:alpaca, 'SQA::DataFrame::NoSuchSource') }

          assert_match(/the loaded sqa \S+ has no SQA::DataFrame::NoSuchSource: run 'asgard dev'/, error.message)
          assert_match(/--rotate --sources without alpaca/, error.message)
          assert Refresh.source_wide?(error)
        end

        def test_a_known_adapter_is_its_sqa_class
          assert_equal SQA::DataFrame::Fmp, Refresh.adapter(:fmp)
        end

        def test_execute_with_an_empty_store_says_what_to_do
          out = capture_io { Refresh.new(market: FakeMarket.new({}), stock_class: FakeStock).execute }.first

          assert_match(/No stocks in sqa.db yet/, out)
        end
      end

      class RefreshRotationTest < Minitest::Test
        SOURCES = %i[yahoo_finance fmp alpha_vantage].freeze

        def test_each_call_starts_one_source_further_on
          rotation = Refresh::Rotation.new(SOURCES)

          assert_equal SOURCES, rotation.next_order
          assert_equal %i[fmp alpha_vantage yahoo_finance], rotation.next_order
          assert_equal %i[alpha_vantage yahoo_finance fmp], rotation.next_order
          assert_equal SOURCES, rotation.next_order
        end

        def test_dropping_the_upcoming_source_moves_on_to_the_one_after
          rotation = Refresh::Rotation.new(SOURCES)
          rotation.next_order # yahoo; fmp is next
          rotation.drop(:fmp)

          assert_equal %i[alpha_vantage yahoo_finance], rotation.next_order
        end

        def test_dropping_an_earlier_source_keeps_the_upcoming_one
          rotation = Refresh::Rotation.new(SOURCES)
          rotation.next_order # yahoo
          rotation.next_order # fmp; alpha_vantage is next
          rotation.drop(:yahoo_finance)

          assert_equal %i[alpha_vantage fmp], rotation.next_order
        end

        def test_dropping_the_last_source_in_line_wraps_around
          rotation = Refresh::Rotation.new(SOURCES)
          2.times { rotation.next_order } # alpha_vantage is next
          rotation.drop(:alpha_vantage)

          assert_equal %i[yahoo_finance fmp], rotation.next_order
        end

        def test_once_everything_is_dropped_there_is_nothing_to_try
          rotation = Refresh::Rotation.new(%i[fmp])
          rotation.drop(:fmp)
          rotation.drop(:fmp)

          assert_empty rotation
          assert_empty rotation.next_order
        end
      end
    end
  end
end
