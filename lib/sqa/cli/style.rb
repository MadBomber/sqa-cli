# frozen_string_literal: true

require 'pastel'
require 'tty-table'

module SQA
  module CLI
    # Terminal styling shared by the report commands.
    #
    # Every tone carries a symbol as well as a color (▲ up, ▼ down, ■ neutral),
    # so the meaning survives a monochrome terminal, `NO_COLOR`, or output
    # piped to a file. Colors are the bright, bold variants for contrast.
    #
    # @example
    #   Style.mark(:down, 'BEAR')     # => "▼ BEAR" in bold bright red
    #   Style.tone_of(-0.4)           # => :down
    module Style
      MARKERS = { up: '▲', down: '▼', neutral: '■' }.freeze
      COLORS  = { up: :bright_green, down: :bright_red, neutral: :bright_yellow }.freeze

      # FPOP directions and regime types mapped to a tone.
      TONES = {
        UP: :up, DOWN: :down, UNCERTAIN: :neutral, FLAT: :neutral,
        bull: :up, bear: :down, sideways: :neutral
      }.freeze

      class << self
        attr_writer :pastel

        def pastel = @pastel ||= Pastel.new(enabled: color?)

        # Whether to emit color: only to a terminal, and never under NO_COLOR.
        #
        # @param io [IO]
        # @param env [Hash]
        # @return [Boolean]
        def color?(io = $stdout, env = ENV) = io.tty? && !env.key?('NO_COLOR')

        # @param value [Numeric]
        # @return [Symbol] :up, :down or :neutral by sign
        def tone_of(value)
          return :up if value.positive?
          return :down if value.negative?

          :neutral
        end

        # @param key [Symbol] An FPOP direction or regime type
        # @return [Symbol] :up, :down or :neutral (unknown keys are neutral)
        def tone_for(key) = TONES[key.to_sym] || TONES.fetch(key.to_s.downcase.to_sym, :neutral)

        # @return [String] text in the tone's bold color
        def tone(tone, text) = pastel.decorate(text.to_s, COLORS.fetch(tone), :bold)

        # @return [String] the tone's marker and text, colored together
        def mark(tone, text) = tone(tone, "#{MARKERS.fetch(tone)} #{text}")

        # @return [String] a signed percentage, e.g. "+1.25%" / "-0.40%"
        def percent(value, digits: 2) = format("%+.#{digits}f%%", value)

        # @return [String] a signed percentage in its sign's tone
        def toned_percent(value, digits: 2) = tone(tone_of(value.round(digits)), percent(value, digits:))

        # @return [String] a section title, bold and bright
        def heading(text) = pastel.bold.bright_cyan(text)

        # @return [String] text in plain bold
        def bold(text) = pastel.bold(text.to_s)

        # Renders a box-drawn table, indented two spaces.
        #
        # @param headers [Array<String>]
        # @param rows [Array<Array>]
        # @param align [Array<Symbol>] :left / :right / :center per column
        # @return [String]
        def table(headers, rows, align: [])
          rendered = TTY::Table.new(headers.map { |h| bold(h) }, rows)
                               .render(:unicode, padding: [0, 1], alignments: align)
          rendered.to_s.lines.map { |line| "  #{line}" }.join
        end

        def print_table(...) = puts(table(...))
      end
    end
  end
end
