# frozen_string_literal: true

require_relative 'base'

module SQA
  module CLI
    module Commands
      # Refresh command - Bring daily prices in sqa.db up to date.
      #
      # The work is SQA::Refresh's (Alpaca batches) or, with --rotate,
      # SQA::Refresh::Rotating's (one ticker at a time, dealt to the sources
      # in turn); this command picks one, prints a line per ticker, each
      # source dropped from a rotation, and a tally.
      class Refresh < Base
        DEFAULTS     = { tickers: [], rotate: false, sources: %w[alpaca yahoo_finance fmp alpha_vantage] }.freeze
        OPTION_TYPES = { tickers: :downcase_list, sources: :downcase_list }.freeze
        DESCRIPTION  = <<~TEXT
          Download newer daily prices into sqa.db. With no tickers, every
          stock already in the store is refreshed; named tickers are refreshed,
          or downloaded in full the first time.

          By default everything comes from Alpaca in batches: tickers whose
          newest stored bar is on the same day share requests of up to 100
          tickers each, so a whole store updates in a few requests. Needs
          APCA_API_KEY_ID and APCA_API_SECRET_KEY. A ticker with no stored
          prices is downloaded in full on its own.

          --rotate fetches one ticker at a time instead, dealing tickers to the
          sources in turn: the first ticker goes to the first source, the
          second to the next, and so on (--sources, default
          alpaca,yahoo_finance,fmp,alpha_vantage). When a source cannot serve
          a ticker, the next source is tried for it. A source that answers
          with a rate limit or a used-up quota is dropped for the rest of the
          run.

          Either way, a ticker that already has the last completed session is
          skipped without asking anyone.

          Examples:
            sqa refresh
            sqa refresh nvda amd
            sqa refresh --rotate
            sqa refresh --rotate --sources fmp,yahoo_finance
        TEXT

        # Keys of the options hash that are handed to SQA::Refresh untouched
        # rather than parsed: :market, :stock_class, :source_classes and
        # :session (see SQA::Refresh#initialize). They exist for tests and
        # embedding.
        PASSED_THROUGH = %i[market stock_class source_classes session].freeze

        # @param options [Hash] Parsed options, plus any of {PASSED_THROUGH}
        def initialize(options = {})
          given    = options.to_h.transform_keys(&:to_sym)
          @refresh = given.slice(*PASSED_THROUGH).compact
          super(given.except(*PASSED_THROUGH))
        end

        # @return [Array<SQA::Refresh::Outcome>, nil] nil when there was nothing to refresh
        def execute
          run = refresher
          return puts('No stocks in sqa.db yet; name the tickers to download.') if run.tickers.empty?

          count = run.tickers.size
          print_header("Refreshing #{count} ticker#{'s' unless count == 1} via #{run.via}")
          report(run)
        end

        # The refresh these options ask for.
        #
        # @return [SQA::Refresh] a SQA::Refresh::Rotating with --rotate
        # @raise [ArgumentError] for a source SQA::Refresh has no adapter for
        def refresher
          tickers = options[:tickers]
          return SQA::Refresh.new(tickers:, **@refresh) unless options[:rotate]

          SQA::Refresh::Rotating.new(tickers:, sources: options[:sources], on_drop: method(:report_drop), **@refresh)
        end

        # Runs the refresh, printing each ticker's line as it comes back,
        # then the tally.
        #
        # @param run [SQA::Refresh]
        # @return [Array<SQA::Refresh::Outcome>]
        def report(run)
          width = run.tickers.map(&:size).max
          run.run { puts it.line(width) }.tap { puts "\n#{run.tally(it)}" }
        end

        # @param source [Symbol]
        # @param error [Exception]
        # @return [void]
        def report_drop(source, error)
          puts "  -- dropping #{source} from the rotation: #{SQA::Refresh.clip(error.message)}"
        end
      end
    end
  end
end
