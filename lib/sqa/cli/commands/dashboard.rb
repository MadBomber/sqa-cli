# frozen_string_literal: true

require_relative 'base'

module SQA
  module CLI
    module Commands
      # Dashboard command - Write an interactive HTML dashboard (via sqa-chart)
      # and open it in the browser.
      #
      # Prices come from sqa's market store; SQA::Chart::Dashboard builds a
      # Vega page that runs in the browser, so neither vl-convert nor iTerm2
      # is needed. --refresh updates the store first; otherwise nothing is
      # downloaded.
      class Dashboard < Base
        DEFAULTS     = { days: 365, peers: %w[spy], output: nil, open: true, refresh: false }.freeze
        OPTION_TYPES = { days: :integer, peers: :downcase_list }.freeze
        BROWSER      = ->(path) { system('open', path) }
        DESCRIPTION  = <<~TEXT
          Write an interactive dashboard for one stock and open it in the browser:
          candles with moving averages and Bollinger bands, volume profile, RSI,
          MACD, oscillators, performance against peer tickers, drawdown, a
          daily-return heatmap and a snapshot grid, all zoomable, over the last
          --days calendar days (at least 30) of sqa's market store.

          Writes TICKER_dashboard.html in the current directory unless --output
          names a file (.json writes the bare Vega spec). Needs a browser with
          network access (Vega loads from a CDN); no vl-convert or iTerm2.
          --refresh downloads newer prices for the ticker, its peers and SPY
          (the beta benchmark) first.

          Examples:
            sqa dashboard -t NVDA
            sqa dashboard -t KO -d 1095 -p spy,pep
            sqa dashboard -t IBM -o ~/charts/ibm.html --no-open
            sqa dashboard -t AAPL --refresh
        TEXT

        # Like every command, takes one options hash. Three extra keys exist
        # for tests and embedding: :market (anything shaped like
        # SQA::Store::Market; default SQA::Store.market), :opener (called with
        # the written page's path; default {BROWSER}) and :refresher (called
        # with the tickers to update; default SQA::Chart::Dashboard.refresh).
        #
        # @param options [Hash] Parsed options
        def initialize(options = {})
          given      = options.to_h.transform_keys(&:to_sym)
          @market    = given.delete(:market)
          @opener    = given.delete(:opener) || BROWSER
          @refresher = given.delete(:refresher)
          super(given)
        end

        # @return [String] the path written
        def execute
          require 'sqa/chart'

          refresh if options[:refresh]
          board = SQA::Chart::Dashboard.new(options[:ticker], days: options[:days], peers: options[:peers],
                                                               market: @market || SQA::Store.market)
          path  = board.write(options[:output] || board.default_filename)
          puts "Dashboard saved to #{path}"
          @opener.call(path) if open?(path)
          path
        end

        # The ticker, its peers and the beta benchmark, lower-cased, once each.
        #
        # @return [Array<String>]
        def refresh_tickers
          [options[:ticker], *options[:peers], SQA::Chart::Dashboard::Dataset::BENCHMARK].map(&:downcase).uniq
        end

        # @param path [String]
        # @return [Boolean] true for an HTML page when --open is on (the default)
        def open?(path) = options[:open] && File.extname(path).casecmp?('.html')

        private

        def refresh
          refresher = @refresher || ->(tickers) { SQA::Chart::Dashboard.refresh(tickers) }
          refresher.call(refresh_tickers)
        end
      end
    end
  end
end
