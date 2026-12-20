# frozen_string_literal: true

require_relative 'base'

module SQA
  module CLI
    module Commands
      # Refresh command - Bring daily prices in sqa.db up to date.
      #
      # Each ticker is loaded with SQA::Stock.new, which downloads full
      # history for a ticker the store has never seen and only the bars since
      # the newest stored one for a ticker it has. SQA::Stock decides whether
      # to ask at all: it skips a ticker that is already current, one asked
      # about within SQA.config.price_recheck_minutes, and every ticker when
      # SQA.config.lazy_update is on.
      class Refresh < Base
        DEFAULTS     = { tickers: [] }.freeze
        OPTION_TYPES = { tickers: :downcase_list }.freeze
        DESCRIPTION  = <<~TEXT
          Download newer daily prices into sqa.db. With no tickers, every
          stock already in the store is refreshed; named tickers are refreshed,
          or downloaded in full the first time.

          Each ticker goes through SQA::Stock.new, so a ticker that is already
          current, or was checked within the last price_recheck_minutes
          (default 30), is not asked about again. Nothing is downloaded while
          lazy_update is on (SQA_LAZY_UPDATE). A ticker that fails is reported
          and skipped; the rest still run.

          Examples:
            sqa refresh
            sqa refresh nvda amd
            sqa refresh NVDA,AMD,SPY
        TEXT

        # What one ticker's refresh did: the newest stored date and the bar
        # count before and after, or the error that stopped it.
        Outcome = Data.define(:ticker, :before_date, :after_date, :added, :error) do
          # @return [String] one line for the report
          def summary
            return "skipped (#{error.class}: #{error.message})" if error
            return "downloaded #{added} bars through #{after_date}" if before_date.nil?
            return "up to date (#{after_date})" if added.zero?

            "#{before_date} -> #{after_date} (+#{added} bars)"
          end
        end

        # Like every command, takes one options hash. Two extra keys exist for
        # tests and embedding: :market (anything shaped like
        # SQA::Store::Market; default SQA::Store.market) and :stock_class
        # (built with ticker:; default SQA::Stock).
        #
        # @param options [Hash] Parsed options
        def initialize(options = {})
          given        = options.to_h.transform_keys(&:to_sym)
          @market      = given.delete(:market)
          @stock_class = given.delete(:stock_class)
          super(given)
        end

        # @return [Array<Outcome>]
        def execute
          names = tickers
          return puts('No stocks in sqa.db yet; name the tickers to download.') if names.empty?

          print_header("Refreshing #{names.size} ticker#{'s' unless names.size == 1}")
          width = names.map(&:size).max
          names.map do |name|
            refresh_one(name).tap { puts "  #{it.ticker.upcase.ljust(width)}  #{it.summary}" }
          end
        end

        # The named tickers, or every stock in the store when none are named.
        #
        # @return [Array<String>] lower-cased, once each
        def tickers = (options[:tickers].empty? ? market.stock_tickers : options[:tickers]).uniq

        # Loads one ticker through the stock class and records what changed.
        #
        # @param name [String]
        # @return [Outcome]
        def refresh_one(name)
          before_date  = market.last_price_date(name)
          before_count = market.price_count(name)
          stock_class.new(ticker: name)
          Outcome.new(ticker: name, before_date:, after_date: market.last_price_date(name),
                      added: market.price_count(name) - before_count, error: nil)
        rescue StandardError => e
          Outcome.new(ticker: name, before_date:, after_date: before_date, added: 0, error: e)
        end

        private

        def market = @market ||= SQA::Store.market

        def stock_class = @stock_class || SQA::Stock
      end
    end
  end
end
