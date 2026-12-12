# frozen_string_literal: true

require_relative 'base'

module SQA
  module CLI
    module Commands
      # Chart command - Draw a price chart inline in iTerm2 (via sqa-chart).
      #
      # Prices come from sqa's market store; sqa-chart builds a Vega-Lite spec,
      # vl-convert renders it, and imgcat displays it. With --output the chart
      # is written to a file instead, so iTerm2 is not needed.
      class Chart < Base
        TYPES        = %w[candle line].freeze
        DEFAULTS     = { days: 180, type: 'candle', sma: %w[20 50], width: nil, output: nil }.freeze
        OPTION_TYPES = { days: :integer, sma: :list }.freeze
        DESCRIPTION  = <<~TEXT
          Draw a price chart inline in the terminal: candlesticks (or a close
          line) with moving averages over a volume panel.

          Needs vl-convert on your PATH (https://github.com/vega/vl-convert/releases)
          and iTerm2's imgcat for display. --output writes .png, .svg, .pdf, .html,
          or the Vega-Lite .json instead of displaying.

          Examples:
            sqa chart -t IBM
            sqa chart -t KO --type line -d 365
            sqa chart -t IBM --sma 10,30 -W 80%
            sqa chart -t IBM --sma none -o ibm.svg
        TEXT

        # Like every command, takes one options hash. Two extra keys exist for
        # tests and embedding: :market (anything shaped like SQA::Store::Market;
        # default SQA::Store.market) and :terminal (default an imgcat Terminal
        # sized by --width).
        #
        # @param options [Hash] Parsed options
        def initialize(options = {})
          given     = options.to_h.transform_keys(&:to_sym)
          @market   = given.delete(:market)
          @terminal = given.delete(:terminal)
          super(given)
        end

        def execute
          require 'sqa/chart'

          spec   = SQA::Chart::PriceChart.new(@options[:ticker], **chart_options).spec
          output = @options[:output]
          return SQA::Chart.display(spec, terminal: terminal) unless output

          SQA::Chart::Renderer.new.render(spec, output)
          puts "Chart saved to #{output}"
        end

        # @return [Array<Integer>] Moving-average periods; "none" means none
        def sma_periods
          periods = @options[:sma]
          periods == ['none'] ? [] : periods.map { Integer(it) }
        end

        private

        def chart_options
          { days: @options[:days], type: @options[:type].to_sym, sma: sma_periods,
            market: @market || SQA::Store.market }
        end

        def terminal = @terminal || SQA::Chart::Terminal.new(width: @options[:width])
      end
    end
  end
end
