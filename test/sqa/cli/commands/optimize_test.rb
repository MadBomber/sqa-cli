# frozen_string_literal: true

require 'test_helper'
require 'lite/statistics'
require 'lite/statistics/monkey_patches' # what `require "sqa"` loads for Array#standard_deviation

module SQA
  module CLI
    module Commands
      class OptimizeTest < Minitest::Test
        Stock = Struct.new(:df)

        def stock(prices_by_date)
          Stock.new({ 'timestamp' => prices_by_date.keys, 'adj_close_price' => prices_by_date.values })
        end

        def test_aligned_prices_keeps_only_the_dates_every_stock_has
          long  = stock('2026-01-01' => 10.0, '2026-01-02' => 11.0, '2026-01-05' => 12.0)
          short = stock('2026-01-05' => 6.0, '2026-01-02' => 5.0)

          assert_equal [[11.0, 12.0], [5.0, 6.0]], OptimizeStockLoader.aligned_prices([long, short])
        end

        def test_prices_by_date_skips_missing_prices
          frame = { 'timestamp' => %w[a b], 'adj_close_price' => [1.0, nil] }

          assert_equal({ 'a' => 1.0 }, OptimizeStockLoader.prices_by_date(frame))
        end

        def test_returns_matrix_rows_have_equal_length
          long  = stock('2026-01-01' => 10.0, '2026-01-02' => 11.0, '2026-01-05' => 12.1)
          short = stock('2026-01-02' => 5.0, '2026-01-05' => 6.0)
          matrix = OptimizeStockLoader.calculate_returns_matrix([long, short])

          assert_equal [1, 1], matrix.map(&:size)
          assert_in_delta 0.1, matrix[0][0]
          assert_in_delta 0.2, matrix[1][0]
        end

        def test_daily_returns
          returns = OptimizeStockLoader.daily_returns([10.0, 11.0, 9.9])

          assert_in_delta 0.1, returns[0]
          assert_in_delta(-0.1, returns[1])
        end

        def test_loading_progress_only_under_verbose
          assert_nil Optimize.new.send(:loading_progress)

          progress = Optimize.new(verbose: true).send(:loading_progress)

          assert_equal "  Loading MSFT...\n", capture_io { progress.call('MSFT') }.first
        end

        def test_expected_performance_without_a_return
          output = capture_io { OptimizeResultReport.print_expected_performance(volatility: 0.2) }.first

          assert_match(/Volatility: 20\.0%/, output)
          refute_match(/Return:/, output)
        end

        def test_return_stats_print_annualized_return_and_volatility
          returns = [0.01, -0.01, 0.02, 0.0]
          output  = capture_io { OptimizeRiskReport.print_stock_return_stats(returns) }.first

          assert_match(/Annual Return: 126\.0%/, output)
          assert_match(/Volatility: #{(returns.standard_deviation * Math.sqrt(252) * 100).round(2)}%/, output)
        end
      end
    end
  end
end
