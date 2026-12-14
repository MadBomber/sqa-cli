# frozen_string_literal: true

require 'test_helper'

module SQA
  module CLI
    module Commands
      class KbsTest < Minitest::Test
        def test_price_series_reads_columns_from_the_frame
          frame  = { 'adj_close_price' => [1.0], 'high_price' => [2.0], 'low_price' => [0.5], 'volume' => [100] }
          series = KbsVectorBuilder::PriceSeries.from_df(frame)

          assert_equal({ prices: [1.0], volumes: [100], highs: [2.0], lows: [0.5] }, series.to_h)
        end
      end
    end
  end
end
