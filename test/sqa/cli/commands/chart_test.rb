# frozen_string_literal: true

require 'test_helper'
require 'sqa'
require 'sqa/chart'
require 'json'
require 'tmpdir'

module SQA
  module CLI
    module Commands
      class ChartTest < Minitest::Test
        # Stands in for SQA::Store::Market so the tests never touch sqa.db.
        class FakeMarket
          def initialize
            days  = (Date.new(2026, 1, 1)..Date.new(2026, 6, 30)).reject { it.saturday? || it.sunday? }
            @rows = days.each_with_index.map do |day, index|
              close = 100.0 + index
              { 'timestamp' => day.to_s, 'open_price' => close - 0.5, 'high_price' => close + 1,
                'low_price' => close - 1, 'close_price' => close, 'adj_close_price' => close, 'volume' => 1_000 }
            end
          end

          def prices(_ticker, from: nil, to: nil)
            @rows.select { it['timestamp'].between?(from.to_s, to.to_s) }
          end

          def last_price_date(ticker) = ticker == 'ibm' ? @rows.last['timestamp'] : nil

          def stock(_ticker) = { 'name' => 'International Business Machines' }
        end

        # Records what would have been shown instead of calling imgcat.
        class FakeTerminal
          attr_reader :shown

          def show(path)
            @shown = File.size(path)
            true
          end
        end

        def chart(**) = Chart.new(ticker: 'ibm', market: FakeMarket.new, **)

        def test_defaults
          options = Chart.new.options

          assert_equal 180, options[:days]
          assert_equal 'candle', options[:type]
          assert_equal [20, 50], Chart.new.sma_periods
        end

        def test_sma_accepts_comma_list_and_none
          assert_equal [10, 30], Chart.new(sma: ['10,30']).sma_periods
          assert_empty Chart.new(sma: ['none']).sma_periods
        end

        def test_output_writes_vega_lite_json
          Dir.mktmpdir do |dir|
            path = File.join(dir, 'ibm.json')
            output = capture_io { chart(days: 30, output: path).execute }.join

            assert_match(/Chart saved to/, output)
            spec = JSON.parse(File.read(path))
            assert_equal 'IBM', spec.dig('title', 'text')
            assert_equal(%w[rule bar line], spec['vconcat'][0]['layer'].map { it.dig('mark', 'type') })
          end
        end

        def test_line_type_without_sma
          Dir.mktmpdir do |dir|
            path = File.join(dir, 'ibm.json')
            capture_io { chart(type: 'line', sma: ['none'], output: path).execute }

            layers = JSON.parse(File.read(path))['vconcat'][0]['layer']
            assert_equal(['line'], layers.map { it.dig('mark', 'type') })
          end
        end

        def test_display_renders_png_for_terminal
          skip 'vl-convert not installed' unless system('which vl-convert > /dev/null 2>&1')

          terminal = FakeTerminal.new
          Chart.new(ticker: 'ibm', days: 30, market: FakeMarket.new, terminal: terminal).execute

          assert_operator terminal.shown, :>, 0
        end

        def test_unknown_ticker_raises
          error = assert_raises(SQA::Chart::Error) { chart(ticker: 'zzz').execute }
          assert_match(/no price history for ZZZ/, error.message)
        end
      end
    end
  end
end
