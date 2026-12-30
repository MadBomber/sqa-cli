# frozen_string_literal: true

require 'test_helper'
require 'sqa/cli/price_memo'

module SQA
  module CLI
    class PriceMemoTest < Minitest::Test
      # Counts what is asked of it, as a market store would be asked.
      class CountingStore
        attr_reader :asked

        def initialize = @asked = []

        def stock_tickers
          @asked << :stock_tickers
          %w[ko ibm]
        end

        def prices(ticker, **how)
          @asked << [ticker, how]
          "#{ticker} #{how}"
        end
      end

      def setup
        @store = CountingStore.new
        @memo  = PriceMemo.new(@store)
      end

      def test_tickers_are_read_once
        assert_equal %w[ko ibm], @memo.stock_tickers
        assert_equal %w[ko ibm], @memo.stock_tickers
        assert_equal [:stock_tickers], @store.asked
      end

      def test_prices_are_read_once_for_a_ticker_and_its_keywords
        first = @memo.prices('ko', to: nil, limit: 500)

        assert_same first, @memo.prices('ko', to: nil, limit: 500)
        assert_equal [['ko', { to: nil, limit: 500 }]], @store.asked
      end

      def test_other_keywords_or_tickers_are_read_again
        @memo.prices('ko', to: nil, limit: 500)
        @memo.prices('ko', to: '2026-12-01', limit: 500)
        @memo.prices('ibm', to: nil, limit: 500)

        assert_equal 3, @store.asked.size
      end
    end
  end
end
