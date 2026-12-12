# frozen_string_literal: true

require 'test_helper'

module SQA
  module CLI
    module Commands
      class AnalyzeTest < Minitest::Test
        def setup    = Style.pastel = Pastel.new(enabled: false)
        def teardown = Style.pastel = nil

        DATES = %w[2026-12-01 2026-12-02 2026-12-03 2026-12-04].freeze

        def fpop_result(direction, magnitude, min, max)
          { direction:, magnitude:, min_delta: min, max_delta: max }
        end

        def row(direction, magnitude, days_seen = 10)
          { direction:, magnitude:, days_seen: }
        end

        def seasonal(has_pattern: false, best: [5], worst: [12])
          {
            monthly_returns: { 5 => { avg_return: 0.66, count: 10, positive_days: 6 },
                               12 => { avg_return: -0.11, count: 10, positive_days: 4 } },
            best_months: best, worst_months: worst, has_seasonal_pattern: has_pattern, current_month: 12
          }
        end

        # --- FPOP ---

        def test_fpop_row_counts_the_days_actually_seen
          result = fpop_result(:DOWN, -2.0, -3.0, -1.0)

          assert_equal 2, AnalyzeFpopReport.fpop_row(result, 1, DATES, 10)[:days_seen]
          assert_equal 1, AnalyzeFpopReport.fpop_row(result, 1, DATES, 1)[:days_seen]
          assert_equal '2026-12-02', AnalyzeFpopReport.fpop_row(result, 1, DATES, 10)[:date]
        end

        def test_fpop_recent_indices_cover_the_tail
          assert_equal (5...15), AnalyzeFpopReport.fpop_recent_indices(15)
          assert_equal (0...3), AnalyzeFpopReport.fpop_recent_indices(3)
        end

        def test_fpop_tally
          tally = AnalyzeFpopReport.fpop_tally([row(:DOWN, -4.0), row(:DOWN, -2.0), row(:UNCERTAIN, 0.0)])

          assert_equal({ up: 0, down: 2, neutral: 1, avg: -2.0 }, tally)
        end

        def test_fpop_tally_of_nothing
          assert_equal({ up: 0, down: 0, neutral: 0, avg: 0.0 }, AnalyzeFpopReport.fpop_tally([]))
        end

        # --- Regime ---

        def test_regime_history_rows_are_dated_newest_first
          history = [{ type: :bull, start_index: 0, end_index: 1, duration: 2 },
                     { type: :bear, start_index: 2, end_index: 3, duration: 2 }]
          rows = AnalyzeRegimeReport.regime_history_rows(history, DATES)

          assert_equal({ type: :bear, from: '2026-12-03', to: '2026-12-04', days: 2 }, rows.first)
          assert_equal :bull, rows.last[:type]
        end

        def test_regime_detail
          current = { trend_score: -4.3, strength: :moderate, volatility: :high }

          assert_equal 'price -4.30% vs its 60-day average · MODERATE strength · HIGH volatility',
                       AnalyzeRegimeReport.regime_detail(current, 60)
        end

        def test_regime_detail_skips_missing_parts
          assert_equal '', AnalyzeRegimeReport.regime_detail({ type: :unknown }, 60)
        end

        # --- Seasonal ---

        def test_month_rank
          assert_equal :best, AnalyzeSeasonalReport.month_rank(seasonal, 5)
          assert_equal :worst, AnalyzeSeasonalReport.month_rank(seasonal, 12)
          assert_equal :middle, AnalyzeSeasonalReport.month_rank(seasonal, 1)
        end

        def test_up_days
          assert_equal '60%', AnalyzeSeasonalReport.up_days({ count: 10, positive_days: 6 })
          assert_equal '-', AnalyzeSeasonalReport.up_days({ count: 0, positive_days: 0 })
        end

        def test_monthly_rows_mark_the_current_month
          rows = AnalyzeSeasonalReport.monthly_rows(seasonal)

          assert_equal ['', 'May (best)'], rows.first.first(2)
          assert_equal ['▶', 'December (worst)', '-0.11%', '40%', 10], rows.last
        end

        # --- Summary ---

        def test_majority_tone
          assert_equal :down, AnalyzeSummary.majority_tone({ up: 1, down: 2 })
          assert_equal :up, AnalyzeSummary.majority_tone({ up: 2, down: 0 })
          assert_equal :neutral, AnalyzeSummary.majority_tone({ up: 1, down: 1 })
        end

        def test_fpop_summary_counts_and_flags_incomplete_rows
          report = { periods: 10, recent: [row(:DOWN, -4.0), row(:DOWN, -2.0, 3), row(:UP, 3.0, 1)] }
          tone, label, text = AnalyzeSummary.fpop_summary(report)

          assert_equal :down, tone
          assert_equal 'Recent moves', label
          assert_equal 'after the last 3 sessions: 2 fell, 0 mixed, 1 rose (avg -1.00%) · 2 still incomplete', text
        end

        def test_seasonal_summary_is_neutral_without_a_pattern
          tone, _, text = AnalyzeSummary.seasonal_summary(seasonal)

          assert_equal :neutral, tone
          assert_equal 'December averages -0.11%/day (one of the worst months) · no reliable seasonal pattern', text
        end

        def test_seasonal_summary_takes_the_sign_when_there_is_a_pattern
          assert_equal :down, AnalyzeSummary.seasonal_summary(seasonal(has_pattern: true)).first
        end

        def test_summary_lines_only_for_analyses_that_ran
          lines = AnalyzeSummary.summary_lines({ seasonal: seasonal })

          assert_equal(['Seasonality'], lines.map { |line| line[1] })
        end

        def test_print_summary_lines_up_the_labels
          out, = capture_io { AnalyzeSummary.print_summary({ seasonal: seasonal }) }

          assert_equal "  ■ Seasonality     December averages", out.lines[1][0, 37]
        end

        # --- Command ---

        def test_unknown_methods_are_skipped_with_a_warning
          command = Analyze.new(methods: %w[bogus])
          results = nil
          verbose = $VERBOSE
          $VERBOSE = false # warn is silent when $VERBOSE is nil (ruby -W0)
          _, err = capture_io { results = command.send(:collect_results, nil, DATES) }
          $VERBOSE = verbose

          assert_empty results
          assert_match(/Unknown analysis method: bogus/, err)
        end

        def test_data_line
          line = AnalyzeSummary.data_line('NVDA', ['2014-11-24'] + (['x'] * 3025) + ['2026-12-08'])

          assert_equal 'NVDA · 3,027 trading days · 2014-11-24 → 2026-12-08', line
        end
      end
    end
  end
end
