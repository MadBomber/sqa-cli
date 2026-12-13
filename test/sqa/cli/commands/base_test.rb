# frozen_string_literal: true

require 'test_helper'

module SQA
  module CLI
    module Commands
      class BaseTest < Minitest::Test
        class Sample < Base
          DEFAULTS     = { amount: 1.5, names: %w[a], count: 3, label: nil }.freeze
          OPTION_TYPES = { amount: :float, names: :upcase_list, count: :integer }.freeze
        end

        def test_coerce_shapes_each_type
          assert_in_delta 5000.0, Base.coerce(5000, :float)
          assert_instance_of Float, Base.coerce('5000', :float)
          assert_equal 7, Base.coerce('7', :integer)
          assert_equal 'MSFT', Base.coerce('msft', :upcase)
          assert_equal %w[a b c], Base.coerce(['a,b', ' c '], :list)
          assert_equal %w[a b], Base.coerce('a,,b', :list)
          assert_equal %w[AAPL MSFT], Base.coerce(%w[aapl msft], :upcase_list)
          assert_equal %w[sma rsi], Base.coerce('SMA,RSI', :downcase_list)
        end

        def test_coerce_passes_nil_and_untyped_values_through
          assert_nil Base.coerce(nil, :float)
          assert_equal 'as is', Base.coerce('as is', nil)
          assert_raises(KeyError) { Base.coerce(1, :nope) }
        end

        def test_defaults_and_types_layer_over_the_base
          assert_equal({ ticker: 'AAPL', verbose: false, amount: 1.5, names: %w[a], count: 3, label: nil }, Sample.defaults)
          assert_equal :upcase, Sample.option_types[:ticker]
          assert_equal({ ticker: 'AAPL', verbose: false }, Base.defaults)
        end

        def test_normalize_merges_defaults_and_accepts_string_keys
          options = Sample.normalize('ticker' => 'msft', 'names' => 'x,y', amount: 2)

          assert_equal 'MSFT', options[:ticker]
          assert_equal %w[X Y], options[:names]
          assert_instance_of Float, options[:amount]
          assert_equal 3, options[:count]
          assert_nil options[:label]
        end

        def test_a_nil_option_falls_back_to_its_default
          assert_in_delta 1.5, Sample.normalize(amount: nil)[:amount]
        end

        def test_new_normalizes_and_execute_is_abstract
          assert_equal 'AAPL', Sample.new.options[:ticker]
          assert_equal 9, Sample.new(count: '9').options[:count]
          assert_raises(NotImplementedError) { Sample.new.execute }
        end

        def test_every_command_declares_types_only_for_options_it_has
          [Analyze, Backtest, Finviz, Genetic, Indicators, Kbs, Optimize, Pattern, Show, Stream].each do |klass|
            assert_empty klass.option_types.keys - klass.defaults.keys, "#{klass} types an option it has no default for"
            assert_empty klass.option_types.values - Base::COERCIONS.keys, "#{klass} uses an unknown option type"
          end
        end

        def test_only_finviz_runs_without_sqa
          assert Show.uses_sqa?
          refute Finviz.uses_sqa?
        end
      end
    end
  end
end
