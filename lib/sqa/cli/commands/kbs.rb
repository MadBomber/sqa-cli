#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative 'base'

module SQA
  module CLI
    module Commands
      # Builds the "custom" and "minimal" hand-authored KBS rule sets.
      # Extracted from Kbs because rule construction is a pure factory concern,
      # independent of command options.
      module KbsStrategyBuilder
        module_function

        def create_custom_strategy
          strategy = SQA::Strategy::KBS.new(load_defaults: false)

          add_aggressive_buy_rule(strategy)
          add_conservative_sell_rule(strategy)
          add_volume_breakout_rule(strategy)

          strategy
        end

        def add_aggressive_buy_rule(strategy)
          strategy.add_rule :aggressive_buy do
            on :rsi, { level: :oversold }
            on :stochastic, { zone: :oversold }
            on :bollinger, { position: :below }
            perform do
              kb.assert(:signal, { action: :buy, confidence: :high, reason: :triple_confirmation })
            end
          end
        end

        def add_conservative_sell_rule(strategy)
          strategy.add_rule :conservative_sell do
            on :rsi, { level: :overbought }
            on :trend, { short_term: :down }
            perform do
              kb.assert(:signal, { action: :sell, confidence: :medium, reason: :overbought_downtrend })
            end
          end
        end

        def add_volume_breakout_rule(strategy)
          strategy.add_rule :volume_breakout do
            on :trend, { short_term: :up, strength: :strong }
            on :volume, { level: :high }
            perform do
              kb.assert(:signal, { action: :buy, confidence: :high, reason: :volume_breakout })
            end
          end
        end

        def create_minimal_strategy
          strategy = SQA::Strategy::KBS.new(load_defaults: false)

          add_simple_rsi_rule(strategy)
          add_simple_macd_rule(strategy)

          strategy
        end

        def add_simple_rsi_rule(strategy)
          strategy.add_rule :simple_rsi do
            on :rsi, { level: :oversold }
            perform do
              kb.assert(:signal, { action: :buy, confidence: :medium, reason: :rsi_oversold })
            end
          end
        end

        def add_simple_macd_rule(strategy)
          strategy.add_rule :simple_macd do
            on :macd, { crossover: :bullish }
            perform do
              kb.assert(:signal, { action: :buy, confidence: :medium, reason: :macd_bullish })
            end
          end
        end
      end

      # Builds the OpenStruct data vector (prices, volumes, indicators) that
      # KBS strategies evaluate. Extracted from Kbs because vector construction
      # is a pure function of the stock's data, independent of command options.
      module KbsVectorBuilder
        # The oldest-first price columns the indicators are computed from.
        PriceSeries = Data.define(:prices, :volumes, :highs, :lows) do
          # @param df [SQA::DataFrame]
          # @return [PriceSeries]
          def self.from_df(df)
            new(prices: df['adj_close_price'].to_a, highs: df['high_price'].to_a,
                lows: df['low_price'].to_a, volumes: df['volume'].to_a)
          end
        end

        module_function

        def build_data_vector(stock)
          series = PriceSeries.from_df(stock.df)

          require 'ostruct'
          OpenStruct.new(series.to_h.merge(indicator_fields(series)))
        end

        def indicator_fields(series)
          prices = series.prices
          {
            rsi: SQAI.rsi(prices, period: 14),
            macd: SQAI.macd(prices)
          }.merge(stochastic_and_bollinger_fields(series))
        end

        def stochastic_and_bollinger_fields(series)
          prices = series.prices
          stoch  = SQAI.stoch(series.highs, series.lows, prices)
          bbands = SQAI.bbands(prices)

          {
            stoch_k: stoch.first,
            stoch_d: stoch.last,
            bb_upper: bbands.first,
            bb_middle: bbands[1],
            bb_lower: bbands[2]
          }
        end
      end

      KBS_DESCRIPTION = <<~TEXT
        Run knowledge-based strategy using RETE forward-chaining inference.
      TEXT

      # KBS command - Knowledge-Based Strategy with RETE
      class Kbs < Base
        include KbsStrategyBuilder
        include KbsVectorBuilder

        DEFAULTS     = { rules: 'default', show_rules: false, show_facts: false, backtest: false }.freeze
        OPTION_TYPES = {}.freeze
        DESCRIPTION  = KBS_DESCRIPTION

        def execute
          stock = load_stock
          print_header "Knowledge-Based Strategy (RETE) for #{options[:ticker]}"

          strategy = build_strategy
          maybe_print_rules(strategy)

          print_signal(strategy, build_data_vector(stock))
          maybe_print_facts(strategy)
          maybe_run_backtest(stock, strategy)
        end

        private

        def build_strategy
          case options[:rules]
          when 'custom'
            create_custom_strategy
          when 'minimal'
            create_minimal_strategy
          else
            SQA::Strategy::KBS.new(load_defaults: true)
          end
        end

        def print_signal(strategy, vector)
          print_section 'Executing Strategy'
          signal = strategy.execute(vector)
          puts "\nGenerated Signal: #{signal.to_s.upcase}"
        end

        def maybe_print_rules(strategy)
          return unless options[:show_rules]

          print_section 'Loaded Rules'
          strategy.print_rules
        end

        def maybe_print_facts(strategy)
          return unless options[:show_facts]

          puts "\nAsserted Facts:"
          strategy.print_facts
        end

        def maybe_run_backtest(stock, strategy)
          return unless options[:backtest]

          print_section 'Backtesting KBS Strategy'

          backtest = SQA::Backtest.new(
            stock: stock,
            strategy: strategy,
            initial_capital: 10_000.0,
            commission: 1.0
          )

          results = backtest.run
          print_results(results)
        end
      end
    end
  end
end
