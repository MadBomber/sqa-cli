# frozen_string_literal: true

require_relative 'style'

module SQA
  module CLI
    # One stock's returns over every period and its latest volume against its
    # recent average, measured from sqa.db price rows. `sqa movers` ranks these.
    #
    # @example
    #   mover = Mover.from_rows('ibm', SQA::Store.market.prices('ibm', from: '2026-09-01'))
    #   mover.change_for('1w')   # => 3.4 (percent)
    Mover = Data.define(:ticker, :name, :date, :close, :changes, :volume_ratio) do
      # Period name => trading days back.
      const_set(:PERIODS, { '1d' => 1, '1w' => 5, '1m' => 21, '3m' => 63, '6m' => 126, '1y' => 252 }.freeze)
      const_set(:VOLUME_DAYS, 20)

      class << self
        # Measures a stock from its price rows, oldest first.
        #
        # @param ticker [String]
        # @param rows [Array<Hash>] SQA::Store::Market#prices rows
        # @param name [String, nil]
        # @return [Mover, nil] nil when there are fewer than two closes
        def from_rows(ticker, rows, name: nil)
          closes = rows.map { it['adj_close_price'] || it['close_price'] }
          return nil if closes.compact.size < 2

          new(ticker: ticker.upcase, name:, date: rows.last['timestamp'], close: closes.last,
              changes: self::PERIODS.transform_values { change(closes, it) },
              volume_ratio: volume_ratio(rows.map { it['volume'] }))
        end

        # @param closes [Array<Float>] oldest first
        # @param days [Integer] trading days back
        # @return [Float, nil] percent change, nil without enough history
        def change(closes, days)
          return nil if closes.size <= days

          base = closes[-1 - days]
          base&.positive? ? ((closes.last / base) - 1) * 100 : nil
        end

        # @param volumes [Array<Integer>] oldest first
        # @return [Float, nil] latest volume over the mean of the VOLUME_DAYS before it
        def volume_ratio(volumes)
          prior = volumes[...-1].last(self::VOLUME_DAYS).compact
          latest = volumes.last
          return nil if prior.empty? || latest.nil?

          mean = prior.sum.fdiv(prior.size)
          mean.positive? ? latest / mean : nil
        end

        # Splits movers into those on the newest date in the set and the rest.
        #
        # @param list [Array<Mover>]
        # @return [Array(Array<Mover>, Array<Mover>)]
        def split_current(list)
          latest = list.map(&:date).max
          list.partition { it.date == latest }
        end

        # @param stale [Array<Mover>]
        # @return [String, nil] a note naming the stale stocks, nil when none
        def stale_note(stale)
          return nil if stale.empty?

          "\n  #{stale.size} stock(s) left out with older prices: #{stale.map(&:ticker).sort.join(' ')}\n  " \
            'Run `sqa refresh` to bring them up to date.'
        end
      end

      # @param period [String] a PERIODS key
      # @return [Float, nil]
      def change_for(period) = changes[period]

      # @param board [String] the board's title
      # @param periods [Array<String>] the periods to write, in order
      # @return [Array] one CSV row
      def csv_row(board, periods)
        [board.downcase, ticker, name, date, close,
         *periods.map { change_for(it)&.round(4) }, volume_ratio&.round(4)]
      end

      # @param rank [Integer]
      # @param periods [Array<String>] the periods to show, in order
      # @return [Array<String>] one table row, changes colored by sign
      def display_row(rank, periods)
        ratio = volume_ratio
        [rank, ticker, format('%.2f', close),
         *periods.map { display_change(change_for(it)) }, ratio ? format('%.1fx', ratio) : '—']
      end

      private

      def display_change(value) = value ? Style.toned_percent(value, digits: 1) : '—'
    end
  end
end
