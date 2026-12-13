# frozen_string_literal: true

require 'test_helper'

module SQA
  module CLI
    module Commands
      class IndicatorsTest < Minitest::Test
        module Overlap
          def sma; end
          def ema; end
        end

        module Momentum
          def rsi; end
          def sma; end
        end

        def command(**options)
          Indicators.new(options).tap do |cmd|
            cmd.define_singleton_method(:indicator_modules) { [Overlap, Momentum] }
          end
        end

        def test_available_indicators_come_from_the_category_modules
          assert_equal %i[ema rsi sma], command.send(:available_indicators)
        end

        def test_execute_lists_every_indicator
          output = capture_io { command.execute }.first

          assert_match(/Total: 3 indicators/, output)
          assert_match(/ema, rsi, sma/, output)
        end

        def test_execute_grouped_puts_indicators_under_their_category
          output = capture_io { command(grouped: true).execute }.first

          assert_match(/Momentum Indicators/, output)
          assert_match(/Overlap Studies/, output)
        end
      end
    end
  end
end
