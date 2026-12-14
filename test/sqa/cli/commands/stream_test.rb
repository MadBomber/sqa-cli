# frozen_string_literal: true

require 'test_helper'

module SQA
  module CLI
    module Commands
      class StreamTest < Minitest::Test
        def test_each_update_fills_missing_volumes_and_tracks_position
          series  = StreamSimulationSeries.new(prices: [1.0, 2.0], volumes: [500])
          updates = []
          series.each_update { |price, volume, position| updates << [price, volume, position.to_s] }

          assert_equal [[1.0, 500, '1/2'], [2.0, STREAM_DEFAULT_VOLUME, '2/2']], updates
        end

        def test_position_milestone_every_tenth_update
          assert_predicate StreamPosition.new(index: 0, total: 50), :milestone?
          assert_predicate StreamPosition.new(index: 10, total: 50), :milestone?
          refute_predicate StreamPosition.new(index: 3, total: 50), :milestone?
        end

        def test_count_signal
          signals = [{ signal: :buy }, { signal: :sell }, { signal: :buy }]

          assert_equal 2, StreamSummaryReport.count_signal(signals, :buy)
          assert_equal 0, StreamSummaryReport.count_signal(signals, :hold)
        end
      end
    end
  end
end
