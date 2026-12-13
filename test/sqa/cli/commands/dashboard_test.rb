# frozen_string_literal: true

require 'test_helper'
require 'sqa'
require 'sqa/chart'
require 'json'
require 'tmpdir'

module SQA
  module CLI
    module Commands
      class DashboardTest < Minitest::Test
        # Stands in for SQA::Store::Market so the tests never touch sqa.db:
        # 600 weekdays of bars for IBM and SPY.
        class FakeMarket
          TICKERS = %w[ibm spy].freeze

          def initialize
            days  = (Date.new(2024, 6, 3)..Date.new(2026, 9, 30)).reject { it.saturday? || it.sunday? }
            @rows = days.each_with_index.map do |day, index|
              close = 100.0 + (10 * Math.sin(index / 9.0)) + (index * 0.05)
              { 'timestamp' => day.to_s, 'open_price' => close - 0.5, 'high_price' => close + 1,
                'low_price' => close - 1, 'close_price' => close, 'adj_close_price' => close, 'volume' => 1_000 + index }
            end
          end

          def prices(ticker, from: nil, to: nil)
            return [] unless TICKERS.include?(ticker)

            @rows.select { it['timestamp'].between?(from.to_s, to.to_s) }
          end

          def last_price_date(ticker) = TICKERS.include?(ticker) ? @rows.last['timestamp'] : nil

          def stock(ticker) = TICKERS.include?(ticker) ? { 'name' => 'International Business Machines' } : nil
        end

        def setup
          @opened    = []
          @refreshed = []
        end

        def dashboard(**)
          opened    = @opened
          refreshed = @refreshed
          Dashboard.new(ticker: 'ibm', market: FakeMarket.new, opener: ->(path) { opened << path },
                        refresher: ->(tickers) { refreshed.concat(tickers) }, **)
        end

        def test_defaults
          options = Dashboard.new.options

          assert_equal 365, options[:days]
          assert_equal %w[spy], options[:peers]
          assert options[:open]
          refute options[:refresh]
        end

        def test_peers_accept_a_comma_list_in_any_case
          assert_equal %w[spy qqq], Dashboard.new(peers: ['SPY,qqq']).options[:peers]
        end

        def test_writes_the_page_and_opens_it
          Dir.mktmpdir do |dir|
            path = File.join(dir, 'ibm.html')
            out  = capture_io { assert_equal path, dashboard(output: path).execute }.join

            assert_match(/Dashboard saved to #{Regexp.escape(path)}/, out)
            assert_match(/\A<!DOCTYPE html>/, File.read(path))
            assert_includes File.read(path), 'International Business Machines'
            assert_equal [path], @opened
          end
        end

        def test_default_file_goes_in_the_current_directory
          Dir.mktmpdir do |dir|
            Dir.chdir(dir) { capture_io { dashboard(open: false).execute } }

            assert File.file?(File.join(dir, 'ibm_dashboard.html'))
            assert_empty @opened
          end
        end

        def test_json_output_is_the_vega_spec_and_is_not_opened
          Dir.mktmpdir do |dir|
            path = File.join(dir, 'ibm.json')
            capture_io { dashboard(output: path, days: 90).execute }

            assert_match(%r{vega/v6}, JSON.parse(File.read(path))['$schema'])
            assert_empty @opened
          end
        end

        def test_refresh_updates_ticker_peers_and_benchmark_first
          Dir.mktmpdir do |dir|
            capture_io { dashboard(output: File.join(dir, 'ibm.html'), peers: ['qqq,spy'], refresh: true).execute }
          end

          assert_equal %w[ibm qqq spy], @refreshed
        end

        def test_no_refresh_by_default
          Dir.mktmpdir { |dir| capture_io { dashboard(output: File.join(dir, 'ibm.html')).execute } }

          assert_empty @refreshed
        end

        def test_too_few_days_raises
          error = assert_raises(SQA::Chart::Error) { dashboard(days: 10).execute }
          assert_match(/at least 30/, error.message)
        end

        def test_unknown_ticker_raises
          assert_raises(SQA::Chart::Error) { dashboard(ticker: 'zzz').execute }
        end

        def test_open_only_for_html
          command = dashboard

          assert command.open?('a/ibm.HTML')
          refute command.open?('ibm.json')
          refute dashboard(open: false).open?('ibm.html')
        end
      end
    end
  end
end
