# frozen_string_literal: true

require 'test_helper'

module SQA
  module CLI
    module Commands
      class GeneticTest < Minitest::Test
        Vector = Struct.new(:prices)

        def strategy_from(factory)
          factory.send(:create_rsi_strategy, period: 14, buy_threshold: 30, sell_threshold: 70)
        end

        def test_a_strategy_built_by_the_command_can_trade
          # Regression: the command includes the factory, whose module_function
          # methods are private there; the strategy must not call back into it.
          strategy = strategy_from(Genetic.new)

          assert_equal :hold, strategy.trade(Vector.new([1.0, 2.0]))
          assert_equal :hold, strategy.trade(Object.new)
        end

        def test_rsi_signal_thresholds
          assert_equal :buy, GeneticRsiStrategyFactory.rsi_signal(20, 30, 70)
          assert_equal :sell, GeneticRsiStrategyFactory.rsi_signal(80, 30, 70)
          assert_equal :hold, GeneticRsiStrategyFactory.rsi_signal(50, 30, 70)
        end
      end
    end
  end
end
