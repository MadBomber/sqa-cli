# frozen_string_literal: true

require 'date'
require_relative 'base'
require_relative '../style'

module SQA
  module CLI
    module Commands
      # FPOP (Future Period Loss/Profit): for each trading day, the worst and
      # best move over the following N trading days. It describes what
      # *happened* after a date, so it is hindsight, not a forecast — and the
      # most recent rows have fewer than N days behind them yet.
      module AnalyzeFpopReport
        module_function

        RECENT_ROWS = 10
        SETUP_ROWS  = 5
        SETUP_BAR   = { min_magnitude: 5.0, max_risk: 25.0, directions: [:UP] }.freeze

        # @param prices [Array<Float>] Adjusted closes, oldest first
        # @param dates [Array] Dates aligned with prices
        # @param periods [Integer] Trading days to look ahead
        # @return [Hash] :periods, :recent and :setups (rows from {fpop_row})
        def fpop_report(prices, dates, periods)
          analysis = SQA::FPOP.fpl_analysis(prices, fpop: periods)
          setups   = SQA::FPOP.filter_by_quality(analysis, **SETUP_BAR).last(SETUP_ROWS)

          {
            periods:,
            recent: fpop_recent_indices(analysis.size).map { |i| fpop_row(analysis[i], i, dates, periods) },
            setups: setups.map { |i| fpop_row(analysis[i], i, dates, periods) }
          }
        end

        # @return [Range] indices of the last RECENT_ROWS analysis entries
        def fpop_recent_indices(size) = ([size - RECENT_ROWS, 0].max...size)

        # @param result [Hash] One entry of SQA::FPOP.fpl_analysis
        # @return [Hash] :date, :direction, :magnitude, :worst, :best, :days_seen
        def fpop_row(result, index, dates, periods)
          {
            date: dates[index].to_s, direction: result[:direction], magnitude: result[:magnitude],
            worst: result[:min_delta], best: result[:max_delta],
            days_seen: [periods, dates.size - 1 - index].min
          }
        end

        # @param rows [Array<Hash>] FPOP rows
        # @return [Hash] :up, :down, :neutral counts and :avg magnitude
        def fpop_tally(rows)
          counts = rows.map { |row| Style.tone_for(row[:direction]) }.tally
          avg    = rows.empty? ? 0.0 : rows.sum { |row| row[:magnitude] } / rows.size

          { up: counts.fetch(:up, 0), down: counts.fetch(:down, 0), neutral: counts.fetch(:neutral, 0), avg: }
        end

        def print_fpop(report)
          periods = report[:periods]
          puts Style.bold("What happened next — worst and best move within #{periods} trading days of each date")
          Style.print_table(%w[Date Outcome Avg Worst Best Days], report[:recent].map { |row| fpop_table_row(row, periods) },
                            align: %i[left left right right right right])
          puts "  * fewer than #{periods} trading days have passed since this date, so the row is incomplete." if
            report[:recent].any? { |row| row[:days_seen] < periods }
          print_fpop_setups(report[:setups])
        end

        def fpop_table_row(row, periods)
          seen = row[:days_seen]
          days = seen < periods ? "#{seen}*" : seen.to_s
          [row[:date], Style.mark(Style.tone_for(row[:direction]), row[:direction]),
           Style.toned_percent(row[:magnitude]), Style.percent(row[:worst]), Style.percent(row[:best]), days]
        end

        def print_fpop_setups(setups)
          puts "\n#{Style.bold('Past strong up-moves')} (avg gain ≥ 5%, range ≤ 25%), most recent #{SETUP_ROWS}:"
          return puts('  none found') if setups.empty?

          setups.reverse_each do |row|
            puts "  #{Style.mark(:up, row[:date])}  #{Style.toned_percent(row[:magnitude])} avg  " \
                 "(worst #{Style.percent(row[:worst])}, best #{Style.percent(row[:best])})"
          end
        end
      end

      # Market regime (bull / bear / sideways) now, and how it has changed.
      module AnalyzeRegimeReport
        module_function

        HISTORY_ROWS = 5

        # @return [Hash] :current (SQA::MarketRegime.detect) and :history rows
        def regime_report(stock, dates, window)
          history = SQA::MarketRegime.detect_history(stock, window:).last(HISTORY_ROWS)

          { window:, current: SQA::MarketRegime.detect(stock, window:), history: regime_history_rows(history, dates) }
        end

        # @param history [Array<Hash>] SQA::MarketRegime.detect_history entries
        # @return [Array<Hash>] :type, :from, :to, :days — newest first
        def regime_history_rows(history, dates)
          history.reverse.map do |r|
            { type: r[:type], from: dates[r[:start_index]].to_s, to: dates[r[:end_index]].to_s, days: r[:duration] }
          end
        end

        # @return [String] e.g. "price -4.30% vs its 60-day average · MODERATE strength · HIGH volatility"
        def regime_detail(current, window)
          parts = []
          parts << "price #{Style.percent(current[:trend_score])} vs its #{window}-day average" if current[:trend_score]
          parts << "#{current[:strength].to_s.upcase} strength" if current[:strength]
          parts << "#{current[:volatility].to_s.upcase} volatility" if current[:volatility]
          parts.join(' · ')
        end

        def print_regime(report)
          current = report[:current]
          label   = Style.mark(Style.tone_for(current[:type]), current[:type].to_s.upcase)
          puts "#{Style.bold('Now:')} #{label}  #{regime_detail(current, report[:window])}"
          puts "\n#{Style.bold('Recent regimes')} (newest first):"
          Style.print_table(%w[Regime From To Days], report[:history].map { |row| regime_table_row(row) },
                            align: %i[left left left right])
        end

        def regime_table_row(row)
          [Style.mark(Style.tone_for(row[:type]), row[:type].to_s.upcase), row[:from], row[:to], row[:days]]
        end
      end

      # Average daily return by calendar month and quarter.
      module AnalyzeSeasonalReport
        module_function

        # @param last_date [#to_s] The newest date in the data; marks the current month
        # @return [Hash] SQA::SeasonalAnalyzer.analyze plus :current_month
        def seasonal_report(stock, last_date)
          SQA::SeasonalAnalyzer.analyze(stock).merge(current_month: Date.parse(last_date.to_s).month)
        end

        # @return [Symbol] :best, :worst or :middle
        def month_rank(seasonal, month)
          return :best if seasonal[:best_months].include?(month)
          return :worst if seasonal[:worst_months].include?(month)

          :middle
        end

        def print_seasonal(seasonal)
          pattern = seasonal[:has_seasonal_pattern] ? 'YES' : 'NO — the months differ too little to rely on'
          puts "#{Style.bold('Seasonal pattern:')} #{pattern}"
          puts "\n#{Style.bold('Average daily return by month')} (▶ = current month):"
          Style.print_table(['', 'Month', 'Avg / day', 'Up days', 'Samples'], monthly_rows(seasonal),
                            align: %i[left left right right right])
          puts "\n#{Style.bold('By quarter:')}  #{quarter_line(seasonal[:quarterly_returns])}"
        end

        def monthly_rows(seasonal)
          seasonal[:monthly_returns].sort.map do |month, stats|
            [month == seasonal[:current_month] ? '▶' : '', month_label(seasonal, month),
             Style.toned_percent(stats[:avg_return]), up_days(stats), stats[:count]]
          end
        end

        def month_label(seasonal, month)
          name = Date::MONTHNAMES[month]
          case month_rank(seasonal, month)
          when :best then "#{name} (best)"
          when :worst then "#{name} (worst)"
          else name
          end
        end

        # @return [String] share of the month's days that closed up, e.g. "54%"
        def up_days(stats)
          return '-' unless stats[:positive_days] && stats[:count].to_i.positive?

          "#{(stats[:positive_days] * 100.0 / stats[:count]).round}%"
        end

        def quarter_line(quarterly)
          quarterly.sort.map { |q, stats| "Q#{q} #{Style.toned_percent(stats[:avg_return])}" }.join('   ')
        end
      end

      # The few lines worth reading first, one per analysis that ran.
      module AnalyzeSummary
        module_function

        LABEL_WIDTH = 15

        # @param results [Hash] :fpop / :regime / :seasonal reports, any subset
        # @return [Array<Array(Symbol, String, String)>] [tone, label, text] lines
        def summary_lines(results)
          [
            (regime_summary(results[:regime]) if results[:regime]),
            (fpop_summary(results[:fpop]) if results[:fpop]),
            (seasonal_summary(results[:seasonal]) if results[:seasonal])
          ].compact
        end

        def regime_summary(report)
          current = report[:current]
          [Style.tone_for(current[:type]), 'Trend now',
           "#{current[:type].to_s.upcase} · #{AnalyzeRegimeReport.regime_detail(current, report[:window])}"]
        end

        def fpop_summary(report)
          tally = AnalyzeFpopReport.fpop_tally(report[:recent])
          tone  = majority_tone(tally)
          text  = "after the last #{report[:recent].size} sessions: #{tally[:down]} fell, #{tally[:neutral]} mixed, " \
                  "#{tally[:up]} rose (avg #{Style.percent(tally[:avg])})#{incomplete_note(report)}"
          [tone, 'Recent moves', text]
        end

        # @return [String] e.g. " · 9 still incomplete", or "" when every row is complete
        def incomplete_note(report)
          count = report[:recent].count { |row| row[:days_seen] < report[:periods] }
          count.zero? ? '' : " · #{count} still incomplete"
        end

        # @return [Symbol] :up or :down when one side outnumbers the other, else :neutral
        def majority_tone(tally)
          return :down if tally[:down] > tally[:up]
          return :up if tally[:up] > tally[:down]

          :neutral
        end

        def seasonal_summary(seasonal)
          month = seasonal[:current_month]
          avg   = seasonal.dig(:monthly_returns, month, :avg_return).to_f
          rank  = AnalyzeSeasonalReport.month_rank(seasonal, month)
          tone  = seasonal[:has_seasonal_pattern] ? Style.tone_of(avg) : :neutral
          text  = "#{Date::MONTHNAMES[month]} averages #{Style.percent(avg)}/day" \
                  "#{" (one of the #{rank} months)" unless rank == :middle}" \
                  "#{' · no reliable seasonal pattern' unless seasonal[:has_seasonal_pattern]}"
          [tone, 'Seasonality', text]
        end

        # @return [String] e.g. "NVDA · 3,027 trading days · 2014-11-24 → 2026-12-08"
        def data_line(ticker, dates)
          count = dates.size.to_s.reverse.scan(/\d{1,3}/).join(',').reverse
          "#{ticker} · #{count} trading days · #{dates.first} → #{dates.last}"
        end

        def print_summary(results)
          puts Style.heading('SUMMARY')
          summary_lines(results).each do |tone, label, text|
            puts "  #{Style.mark(tone, label.ljust(LABEL_WIDTH))} #{text}"
          end
        end
      end

      ANALYZE_DESCRIPTION = <<~TEXT
        Analyze stocks using various methods:
          - fpop:     Future Period Loss/Profit analysis
          - regime:   Market regime detection (bull/bear/sideways)
          - seasonal: Seasonal pattern analysis
          - all:      Run all analyses
      TEXT

      # Analyze command - Run various stock analysis methods.
      #
      # All the analyses run first; the output is then a short summary
      # followed by one section of detail per analysis.
      class Analyze < Base
        include AnalyzeFpopReport
        include AnalyzeRegimeReport
        include AnalyzeSeasonalReport
        include AnalyzeSummary

        METHODS = %w[fpop regime seasonal all].freeze
        # key => [section title, builder method, printer method]
        SECTIONS = {
          regime:   ['Market Regime', :build_regime, :print_regime],
          fpop:     ['FPOP — Future Period Loss/Profit (hindsight, not a forecast)', :build_fpop, :print_fpop],
          seasonal: ['Seasonal Pattern', :build_seasonal, :print_seasonal]
        }.freeze

        DEFAULTS     = { methods: ['all'], fpop_periods: 10, regime_window: 60 }.freeze
        OPTION_TYPES = { methods: :downcase_list, fpop_periods: :integer, regime_window: :integer }.freeze
        DESCRIPTION  = ANALYZE_DESCRIPTION

        def execute
          stock   = load_stock
          dates   = stock.df['timestamp'].to_a
          results = collect_results(stock, dates)

          print_header data_line(@options[:ticker], dates)
          print_summary(results)
          results.each_key { |key| print_details(key, results[key]) }
          puts "\nEducational analysis only — not trading advice."
        end

        private

        def resolved_methods
          @options[:methods].include?('all') ? %w[fpop regime seasonal] : @options[:methods]
        end

        # @return [Hash{Symbol => Hash}] report per method, in SECTIONS order
        def collect_results(stock, dates)
          wanted = resolved_methods
          (wanted - METHODS).each { |method| warn "Unknown analysis method: #{method}" }
          SECTIONS.select { |key, _| wanted.include?(key.to_s) }
                  .to_h { |key, (_, builder, _)| [key, send(builder, stock, dates)] }
        end

        def build_fpop(stock, dates) = fpop_report(stock.df['adj_close_price'].to_a, dates, @options[:fpop_periods])
        def build_regime(stock, dates) = regime_report(stock, dates, @options[:regime_window])
        def build_seasonal(stock, dates) = seasonal_report(stock, dates.last)

        def print_details(key, report)
          title, _, printer = SECTIONS.fetch(key)
          print_section title
          send(printer, report)
        end
      end
    end
  end
end
