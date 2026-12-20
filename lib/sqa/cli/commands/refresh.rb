# frozen_string_literal: true

require_relative 'base'

module SQA
  module CLI
    module Commands
      # Refresh command - Bring daily prices in sqa.db up to date.
      #
      # By default every stale ticker is fetched from Alpaca in batches
      # ({Batch}: one .recent_many call per newest-stored date, up to 100
      # tickers per request). With --rotate, tickers are instead dealt one at
      # a time to the sources in turn (alpaca, yahoo_finance, fmp,
      # alpha_vantage by default); a ticker one source cannot serve moves on
      # to the next, and a source that answers with a rate limit or a used-up
      # quota is dropped from the rotation for the rest of the run.
      #
      # In rotation, a ticker with stored prices is updated the way SQA::Stock updates
      # one -- the source's .recent since the newest stored bar, saved to the
      # store, then the price check recorded -- but called directly, because
      # SQA::Stock only warns about a failed update and this command needs
      # the error to decide what to do next. A ticker with no stored prices
      # is downloaded with SQA::Stock.new.
      class Refresh < Base
        SOURCE_CLASSES = {
          alpaca:        'SQA::DataFrame::Alpaca',
          yahoo_finance: 'SQA::DataFrame::YahooFinance',
          fmp:           'SQA::DataFrame::Fmp',
          alpha_vantage: 'SQA::DataFrame::AlphaVantage'
        }.freeze
        DEFAULTS     = { tickers: [], rotate: false, sources: SOURCE_CLASSES.keys.map(&:to_s) }.freeze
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

        # Like every command, takes one options hash. Extra keys exist for
        # tests and embedding: :market (shaped like SQA::Store::Market;
        # default SQA::Store.market), :stock_class (built with ticker: and
        # source: for a first download; default SQA::Stock), :source_classes
        # (source Symbol => anything answering .recent(ticker, from_date:),
        # and for :alpaca also .recent_many(tickers, from_date:); default
        # {SOURCE_CLASSES}) and :session (the last completed trading
        # Date; default SQA::MarketCalendar.last_completed_session).
        #
        # @param options [Hash] Parsed options
        def initialize(options = {})
          given           = options.to_h.transform_keys(&:to_sym)
          @market         = given.delete(:market)
          @stock_class    = given.delete(:stock_class)
          @source_classes = given.delete(:source_classes)
          @session        = given.delete(:session)
          super(given)
          @rotation = Rotation.new(sources)
          @rotated  = false
        end

        # @return [Array<Outcome>]
        def execute
          names = tickers
          return puts('No stocks in sqa.db yet; name the tickers to download.') if names.empty?

          print_header("Refreshing #{names.size} ticker#{'s' unless names.size == 1} via #{via}")
          run(names).tap { puts "\n#{tally(it)}" }
        end

        # @return [String] the sources this run uses, for the header
        def via = options[:rotate] ? "#{sources.join(', ')} in rotation" : 'alpaca in batches'

        # Refreshes the tickers and prints a line for each: one by one as each
        # finishes with --rotate, otherwise all at once after the batches.
        #
        # @param names [Array<String>]
        # @return [Array<Outcome>] in the order of names
        def run(names)
          width = names.map(&:size).max
          if options[:rotate]
            @rotated = true
            return names.map { refresh_one(it).tap { |outcome| puts outcome.line(width) } }
          end

          batch(names).each { puts it.line(width) }
        end

        # The default run: current tickers skipped, stale ones fetched from
        # Alpaca in batches, new ones downloaded from Alpaca one by one.
        #
        # @param names [Array<String>]
        # @return [Array<Outcome>] in the order of names
        def batch(names)
          last_dates = names.to_h { [it, market.last_price_date(it)] }
          groups     = names.group_by { batch_group(last_dates[it]) }
          batch_groups(groups, last_dates).sort_by { names.index(it.ticker) }
        end

        # @param last_date [String, nil] a ticker's newest stored date
        # @return [Symbol] :current, :stale (batched) or :new (downloaded alone)
        def batch_group(last_date)
          return :new unless last_date

          current?(last_date) ? :current : :stale
        end

        # @param groups [Hash{Symbol => Array<String>}] from {#batch_group}
        # @param last_dates [Hash{String => String, nil}]
        # @return [Array<Outcome>] current, then batched, then downloaded
        def batch_groups(groups, last_dates)
          current, stale, fresh = groups.values_at(:current, :stale, :new).map { it || [] }
          current.map { Outcome.for(it, :current, before_date: last_dates[it]) } +
            Batch.new(market:, source: source_class(:alpaca)).update(last_dates.slice(*stale)) +
            fresh.map { download(it, :alpaca) }
        end

        # The named tickers, or every stock in the store when none are named.
        #
        # @return [Array<String>] lower-cased, once each
        def tickers = (options[:tickers].empty? ? market.stock_tickers : options[:tickers]).uniq

        # The sources to rotate through, in order.
        #
        # @return [Array<Symbol>]
        # @raise [ArgumentError] for a source this command has no adapter for
        def sources
          names   = options[:sources].map(&:to_sym)
          unknown = names - SOURCE_CLASSES.keys
          raise ArgumentError, "unknown source #{unknown.join(', ')}; expected #{SOURCE_CLASSES.keys.join(', ')}" if unknown.any?

          names
        end

        # @return [Array<Symbol>] the sources not yet dropped
        def live_sources = @rotation.live

        # Refreshes one ticker: skipped when current, downloaded when new,
        # otherwise updated.
        #
        # @param name [String]
        # @return [Outcome]
        def refresh_one(name)
          before = market.last_price_date(name)
          return Outcome.for(name, :current, before_date: before) if current?(before)

          before ? update(name, before) : first_download(name)
        end

        # Tries the ticker's rotation sources in order until one answers,
        # dropping any that report a rate limit or used-up quota.
        #
        # @param name [String]
        # @param before [String] the newest stored date
        # @return [Outcome]
        def update(name, before)
          errors = []
          @rotation.next_order.each do |source|
            return attempt(name, source, before, errors)
          rescue StandardError => e
            errors << [source, e]
            drop(source, e) if Refresh.source_wide?(e)
          end
          Outcome.for(name, errors.empty? ? :no_sources : :failed, before_date: before, errors:)
        end

        # Downloads a ticker with no stored prices from its rotation source
        # alone, dropping nothing: SQA::Stock.new already falls back across
        # every source, and its combined error says nothing about one source.
        #
        # @param name [String]
        # @return [Outcome]
        def first_download(name)
          source = @rotation.next_order.first
          source ? download(name, source) : Outcome.for(name, :no_sources)
        end

        # Downloads a ticker's full history with SQA::Stock.new from +source+.
        #
        # @param name [String]
        # @param source [Symbol]
        # @return [Outcome] :downloaded, or :failed with the error
        def download(name, source)
          attempt(name, source, nil, [])
        rescue StandardError => e
          Outcome.for(name, :failed, errors: [[source, e]])
        end

        # Asks one source for a ticker's bars and stores them.
        #
        # @param name [String]
        # @param source [Symbol]
        # @param before [String, nil] the newest stored date, nil for none
        # @param errors [Array] failures on earlier sources for this ticker
        # @return [Outcome]
        # @raise [StandardError] whatever the source raised
        def attempt(name, source, before, errors)
          count = market.price_count(name)
          before ? append(name, source, before) : stock_class.new(ticker: name, source:)
          added  = market.price_count(name) - count
          status = if before.nil? then :downloaded
                   elsif added.positive? then :updated
                   else :no_new_bars
                   end
          Outcome.for(name, status, source:, before_date: before, after_date: market.last_price_date(name), added:, errors:)
        end

        # Fetches bars after +since+ from +source+ and saves them, recording
        # the check -- SQA::Stock#refresh_prices without its rescue.
        #
        # @return [void]
        def append(name, source, since)
          frame = source_class(source).recent(name, from_date: Date.parse(since))
          market.save_prices(name, frame.to_aofh) if frame
          market.record_price_check(name)
        end

        # @param before [String, nil]
        # @return [Boolean] true when the store already holds the last completed session
        def current?(before) = !before.nil? && Date.parse(before) >= session

        # @param outcomes [Array<Outcome>]
        # @return [String] how many ended each way, and which sources are left
        def tally(outcomes)
          counts = outcomes.map(&:status).tally.map { |status, count| "#{status.to_s.tr('_', ' ')} #{count}" }
          "#{counts.join(', ')}.#{rotation_note}"
        end

        # @return [String] which sources survived, after a --rotate run; empty otherwise
        def rotation_note
          return '' unless @rotated

          " Sources still in the rotation: #{live_sources.empty? ? 'none' : live_sources.join(', ')}."
        end

        private

        def drop(source, error)
          @rotation.drop(source)
          puts "  -- dropping #{source} from the rotation: #{Refresh.clip(error.message)}"
        end

        def market = @market ||= SQA::Store.market

        def stock_class = @stock_class || SQA::Stock

        def source_class(source)
          (@source_classes || {})[source] || Refresh.adapter(source)
        end

        def session = @session ||= SQA::MarketCalendar.last_completed_session
      end

      # The sqa adapter class for +source+.
      #
      # @param source [Symbol] a key of Refresh::SOURCE_CLASSES
      # @param name [String] the class to look up (SOURCE_CLASSES' entry by default)
      # @return [Class]
      # @raise [SQA::ConfigurationError] when the loaded sqa has no such adapter
      #   (sqa before 0.0.40 has no Alpaca); source-wide, so --rotate drops it
      def Refresh.adapter(source, name = Refresh::SOURCE_CLASSES.fetch(source))
        Object.const_get(name)
      rescue NameError
        raise SQA::ConfigurationError,
              "the loaded sqa #{SQA::VERSION} has no #{name}: run 'asgard dev' to use the ../sqa checkout " \
              "(or wait for sqa 0.0.40), or use --rotate --sources without #{source}"
      end
    end
  end
end

require_relative 'refresh/rotation'
require_relative 'refresh/outcome'
require_relative 'refresh/batch'
