# frozen_string_literal: true

module SQA
  module CLI
    # Stands in front of a market store and remembers what it read, so that
    # several screens over the same stocks read each stock's prices once.
    # It answers only what SQA::Screener asks of a store, and never writes.
    #
    #   memo = SQA::CLI::PriceMemo.new(SQA::Store.market)
    #   SQA::Screener.named('oversold', store: memo).run
    #   SQA::Screener.named('gainers',  store: memo).run   # no second read
    class PriceMemo
      # @param store [#stock_tickers, #prices] the market store to read from
      def initialize(store)
        @store  = store
        @prices = {}
      end

      # @return [Array<String>] the store's tickers, read once
      def stock_tickers = @stock_tickers ||= @store.stock_tickers

      # @param ticker [String]
      # @param how [Hash] the store's own keywords (to:, limit:, ...)
      # @return [Object] the store's answer, read once for each ticker and keywords
      def prices(ticker, **how) = @prices[[ticker, how]] ||= @store.prices(ticker, **how)
    end
  end
end
