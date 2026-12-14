# frozen_string_literal: true

require_relative 'base'

module SQA
  module CLI
    module Commands
      # Indicators command - Display all available TA-Lib indicators
      class Indicators < Base
        # Category name => matcher. A matcher is either a Set of indicator names,
        # or a callable that receives the indicator name (String) and returns truthy/falsy.
        CATEGORY_MATCHERS = {
          'Overlap Studies (Moving Averages & Bands)' =>
            %w[sma ema wma dema tema trima kama mama t3 ma mavp bbands],
          'Momentum Indicators' =>
            %w[adx adxr apo aroon aroonosc bop cci cmo dx macd macdext macdfix mfi minus_di minus_dm mom
               plus_di plus_dm ppo roc rocp rocr rocr100 rsi stoch stochf stochrsi trix ultosc willr],
          'Volume Indicators' => %w[ad adosc obv],
          'Volatility Indicators' => %w[atr natr trange],
          'Price Transform' => %w[avgprice medprice typprice wclprice],
          'Cycle Indicators' => ->(name) { name.start_with?('ht_') },
          'Pattern Recognition (Candlestick)' => ->(name) { name.start_with?('cdl_') },
          'Statistic Functions' =>
            %w[beta correl linearreg linearreg_angle linearreg_intercept linearreg_slope stddev tsf var],
          'Math Transform' =>
            %w[accbands acos asin atan ceil cos cosh exp floor ln log10 sin sinh sqrt tan tanh sar sarext],
          'Other' => %w[imi midpoint midprice]
        }.freeze
        private_constant :CATEGORY_MATCHERS

        DEFAULTS     = { grouped: false }.freeze
        OPTION_TYPES = {}.freeze
        DESCRIPTION  = <<~TEXT
          Display all available TA-Lib indicators from the sqa-tai gem.
        TEXT

        def execute
          print_header 'Available TA-Lib Indicators'

          indicators = available_indicators

          if options[:grouped]
            display_grouped_indicators(indicators)
          else
            display_flat_list(indicators)
          end
        end

        private

        # SQAI gets its indicators by extending the SQA::TAI::* category
        # modules, so they are those modules' methods, not SQAI.methods(false).
        def indicator_modules
          SQAI.singleton_class.included_modules.select { |mod| mod.name.to_s.start_with?('SQA::TAI::') }
        end

        def available_indicators
          indicator_modules.flat_map { |mod| mod.instance_methods(false) }.uniq.sort
        end

        def display_flat_list(indicators)
          puts "\nTotal: #{indicators.size} indicators\n\n"

          print_columns(indicators)

          puts "\nUse 'sqa indicators --grouped' to see indicators organized by category."
        end

        def display_grouped_indicators(indicators)
          groups = categorize_indicators(indicators)

          puts "\nTotal: #{indicators.size} indicators\n"

          groups.each do |category, items|
            print_section category
            print_columns(items)
            puts
          end
        end

        def categorize_indicators(indicators)
          grouped = CATEGORY_MATCHERS.transform_values { |matcher| indicators_in(matcher, indicators) }
          grouped.reject { |_, items| items.empty? }
        end

        def indicators_in(matcher, indicators)
          indicators.select { |indicator| matches_category?(matcher, indicator) }
        end

        # Prints names six to a line, indented.
        def print_columns(names)
          names.each_slice(6) { |slice| puts "  #{slice.join(', ')}" }
        end

        def matches_category?(matcher, indicator)
          matcher.respond_to?(:call) ? matcher.call(indicator.to_s) : matcher.include?(indicator.to_s)
        end
      end
    end
  end
end
