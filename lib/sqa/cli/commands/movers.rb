# frozen_string_literal: true

require_relative 'base'
require_relative '../mover'
require 'csv'

module SQA
  module CLI
    module Commands
      # Movers command - the biggest gainers and losers among the stocks in sqa.db.
      #
      # Reads only SQA::Store.market (never downloads; run `sqa refresh` first).
      # Each stock's return over every period is measured from its own adjusted
      # closes, counted in trading days, and stocks whose newest bar is older
      # than the newest in the store are left out and counted.
      class Movers < Base
        PERIODS = Mover::PERIODS
        COLUMNS = %w[1d 1w 1m 3m].freeze

        DEFAULTS     = { period: '1w', top: 10, min_volume: nil, gainers: false, losers: false, csv: nil }.freeze
        OPTION_TYPES = { top: :integer, min_volume: :float }.freeze
        DESCRIPTION  = <<~TEXT
          Rank the stocks in sqa.db by their return over a period and show the
          top gainers and losers, with each stock's 1-day, 1-week, 1-month and
          3-month returns and its latest volume against its 20-day average.

          Periods are counted in trading days: 1d=1, 1w=5, 1m=21, 3m=63,
          6m=126, 1y=252. Only stocks already in sqa.db are ranked, and nothing
          is downloaded: run `sqa refresh` first. Stocks whose newest price is
          older than the newest in the store are left out and counted.

          Examples:
            sqa movers                       # top 10 each way over the last week
            sqa movers -p 1d -n 20           # today's 20 biggest moves each way
            sqa movers -p 3m --losers        # 3-month losers only
            sqa movers --min-volume 2        # only moves on at least 2x normal volume
            sqa movers -p 1m --csv movers.csv
        TEXT

        # Takes one options hash like every command. Two extra keys exist for
        # tests and embedding: :market (anything shaped like SQA::Store::Market;
        # default SQA::Store.market) and :today (default Date.today).
        #
        # @param options [Hash] Parsed options
        def initialize(options = {})
          given = options.to_h.transform_keys(&:to_sym)
          @market = given.delete(:market)
          @today  = given.delete(:today)
          super(given)
          validate!
        end

        def execute
          current, stale = Mover.split_current(movers)
          return puts('No stock prices found in sqa.db. Run `sqa refresh` first.') if current.empty?

          board = boards(current)
          print_report(current, board, Mover.stale_note(stale))
          save_csv(board)
        end

        # @return [String] the ranking period
        def period = options[:period]

        # @return [Array<String>] periods shown as columns, in PERIODS order
        def columns = PERIODS.keys & (COLUMNS + [period])

        # Every stock in the store, measured.
        #
        # @return [Array<Mover>]
        def movers
          from = today - calendar_days
          market.stock_tickers.filter_map do |ticker|
            Mover.from_rows(ticker, market.prices(ticker, from:), name: market.stock(ticker)&.dig('name'))
          end
        end

        # The boards to show, gainers first, each ranked and cut to --top.
        #
        # @param list [Array<Mover>] current movers
        # @return [Hash{String => Array<Mover>}] title => movers
        def boards(list)
          ranked = rank(list)
          board  = {}
          board['Gainers'] = ranked.select { it.change_for(period).positive? }.first(options[:top]) if gainers?
          board['Losers']  = ranked.reverse.select { it.change_for(period).negative? }.first(options[:top]) if losers?
          board
        end

        # Movers with a return for the period and enough volume, best first.
        #
        # @param list [Array<Mover>]
        # @return [Array<Mover>]
        def rank(list)
          list.select { it.change_for(period) && volume_ok?(it) }.sort_by { -it.change_for(period) }
        end

        private

        def validate!
          return if PERIODS.key?(period)

          raise ArgumentError, "unknown period #{period.inspect}; use one of #{PERIODS.keys.join(', ')}"
        end

        def market = @market || SQA::Store.market

        def today = @today || Date.today

        # Calendar days that hold the longest lookback shown, with room for holidays.
        def calendar_days = (columns.map { PERIODS.fetch(it) }.max * 7 / 5) + Mover::VOLUME_DAYS + 15

        def gainers? = options[:gainers] || !options[:losers]

        def losers? = options[:losers] || !options[:gainers]

        def volume_ok?(mover)
          minimum = options[:min_volume]
          return true unless minimum

          ratio = mover.volume_ratio
          ratio ? ratio >= minimum : false
        end

        def print_report(current, board, note)
          print_header "Movers over #{period} as of #{current.first.date} (#{current.size} stocks)"
          board.each { |title, list| print_board(title, list) }
          puts note if note
        end

        def print_board(title, list)
          print_section "#{title} (ranked by #{period})"
          return puts('  none') if list.empty?

          Style.print_table(headers, list.each_with_index.map { |mover, index| mover.display_row(index + 1, columns) },
                            align: %i[right left right] + Array.new(columns.size + 1, :right))
        end

        def headers = ['#', 'Ticker', 'Close', *columns.map { it == period ? "#{it} ◆" : it }, 'Vol×']

        def save_csv(board)
          path = options[:csv]
          return unless path

          CSV.open(path, 'w') { write_csv(it, board) }
          puts "\nData saved to #{path}"
        end

        def write_csv(csv, board)
          csv << csv_headers
          board.each { |title, list| write_board(csv, title, list) }
        end

        def csv_headers = ['board', 'ticker', 'name', 'date', 'close', *columns.map { "change_#{it}" }, 'volume_ratio']

        def write_board(csv, title, list) = list.each { csv << it.csv_row(title, columns) }
      end
    end
  end
end
