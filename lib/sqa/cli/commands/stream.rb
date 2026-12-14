#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative 'base'

module SQA
  module CLI
    module Commands
      # Prints the streaming summary/signal breakdown at the end of a run.
      # Extracted from Stream because this reporting concern only depends on
      # the collected signals, not on command options or the stream itself.
      module StreamSummaryReport
        module_function

        def print_streaming_summary(sim_prices, signals_received)
          puts "\nTotal Updates: #{sim_prices.size}"
          puts "Signals Generated: #{signals_received.size}"

          return unless signals_received.any?

          print_signal_breakdown(signals_received)
          print_last_signals(signals_received)
        end

        def print_signal_breakdown(signals_received)
          puts "\nSignal Breakdown:"
          %i[buy sell hold].each do |signal|
            puts "  #{signal.to_s.upcase}: #{count_signal(signals_received, signal)}"
          end
        end

        def count_signal(signals_received, signal)
          signals_received.count { |s| s[:signal] == signal }
        end

        def print_last_signals(signals_received)
          puts "\nLast 5 Signals:"
          signals_received.last(5).each do |s|
            puts "  #{s[:signal].to_s.upcase} at $#{s[:price].round(2)}"
          end
        end
      end

      STREAM_DESCRIPTION = <<~TEXT
        Simulate real-time price streaming with strategy execution.
        Uses historical data to simulate live price updates.
      TEXT

      # Volume used when the history has none for a price.
      STREAM_DEFAULT_VOLUME = 1_000_000

      # The slice of history replayed as live updates: prices and volumes,
      # oldest first, index-aligned.
      StreamSimulationSeries = Data.define(:prices, :volumes) do
        def size = prices.size

        # Yields price, volume and StreamPosition for each update, in order.
        def each_update
          total = size
          prices.each_with_index do |price, idx|
            yield price, volumes[idx] || STREAM_DEFAULT_VOLUME, StreamPosition.new(index: idx, total: total)
          end
        end
      end

      # Where one update falls in the replay: zero-based index of total.
      StreamPosition = Data.define(:index, :total) do
        # Progress is reported on every tenth update, starting with the first.
        def milestone? = (index % 10).zero?

        # @return [String] One-based "n/total"
        def to_s = "#{index + 1}/#{total}"
      end

      # Stream command - Simulate real-time price streaming
      class Stream < Base
        include StreamSummaryReport

        DEFAULTS     = { strategies: ['RSI'], window: 100, updates: 50 }.freeze
        OPTION_TYPES = { strategies: :list, window: :integer, updates: :integer }.freeze
        DESCRIPTION  = STREAM_DESCRIPTION

        def execute
          stock = load_stock
          print_header "Real-Time Streaming Simulation for #{options[:ticker]}"

          print_stream_configuration
          stream = build_stream
          signals_received = attach_signal_callback(stream)
          series = run_simulation(stream, stock)

          print_section 'Streaming Summary'
          print_streaming_summary(series.prices, signals_received)
        end

        private

        def print_stream_configuration
          puts "\nConfiguration:"
          puts "  Strategies: #{options[:strategies].join(', ')}"
          puts "  Window Size: #{options[:window]}"
          puts "  Simulated Updates: #{options[:updates]}"
        end

        def build_stream
          strategy_classes = options[:strategies].map do |name|
            resolve_strategy(name)
          end

          SQA::Stream.new(
            ticker: options[:ticker],
            strategies: strategy_classes,
            window_size: options[:window]
          )
        end

        def attach_signal_callback(stream)
          signals_received = []
          stream.on_signal do |signal, data|
            price, strategy = data.values_at(:price, :strategy)
            signals_received << { signal: signal, price: price, time: Time.now }
            puts "  => Signal: #{signal.to_s.upcase} at $#{price.round(2)} (#{strategy})"
          end
          signals_received
        end

        # @return [StreamSimulationSeries] The series that was replayed
        def run_simulation(stream, stock)
          series = simulation_series(stock)

          print_section 'Starting Stream...'
          simulate_updates(stream, series)
          series
        end

        def simulation_series(stock)
          df      = stock.df
          prices  = df['adj_close_price'].to_a
          volumes = df['volume'].to_a

          start_idx = [prices.size - options[:updates] - options[:window], 0].max
          StreamSimulationSeries.new(prices: prices[start_idx..], volumes: volumes[start_idx..])
        end

        def simulate_updates(stream, series)
          series.each_update do |price, volume, position|
            stream.update(price: price, volume: volume, timestamp: Time.now)
            print_update_progress(price, volume, position)
          end
        end

        def print_update_progress(price, volume, position)
          return unless position.milestone? && options[:verbose]

          puts "  Update #{position}: Price=$#{price.round(2)}, Volume=#{volume}"
        end

        STRATEGY_CLASSES = {
          'RSI' => 'SQA::Strategy::RSI',
          'MACD' => 'SQA::Strategy::MACD',
          'KBS' => 'SQA::Strategy::KBS',
          'CONSENSUS' => 'SQA::Strategy::Consensus'
        }.freeze
        private_constant :STRATEGY_CLASSES

        def resolve_strategy(name)
          class_name = STRATEGY_CLASSES[name.upcase]
          raise "Unknown strategy: #{name}" unless class_name

          Object.const_get(class_name)
        end
      end
    end
  end
end
