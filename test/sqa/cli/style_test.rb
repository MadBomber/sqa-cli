# frozen_string_literal: true

require 'test_helper'
require 'stringio'

module SQA
  module CLI
    class StyleTest < Minitest::Test
      def setup    = Style.pastel = Pastel.new(enabled: false)
      def teardown = Style.pastel = nil

      def test_color_only_on_a_tty_without_no_color
        tty = StringIO.new.tap { |io| io.define_singleton_method(:tty?) { true } }

        assert Style.color?(tty, {})
        refute Style.color?(tty, { 'NO_COLOR' => '1' })
        refute Style.color?(StringIO.new, {})
      end

      def test_tone_of_follows_the_sign
        assert_equal :up, Style.tone_of(0.1)
        assert_equal :down, Style.tone_of(-0.1)
        assert_equal :neutral, Style.tone_of(0)
      end

      def test_tone_for_directions_and_regimes
        assert_equal :down, Style.tone_for(:DOWN)
        assert_equal :neutral, Style.tone_for(:UNCERTAIN)
        assert_equal :up, Style.tone_for(:bull)
        assert_equal :down, Style.tone_for('BEAR')
        assert_equal :neutral, Style.tone_for(:unknown)
      end

      def test_mark_keeps_the_symbol_without_color
        assert_equal '▼ BEAR', Style.mark(:down, 'BEAR')
      end

      def test_percent_is_signed
        assert_equal '+1.25%', Style.percent(1.2501)
        assert_equal '-0.40%', Style.percent(-0.4)
      end

      def test_table_is_indented_and_boxed
        lines = Style.table(%w[A B], [[1, 2]]).lines

        assert(lines.all? { |line| line.start_with?('  ') })
        assert_includes lines[1], '│ A │ B │'
      end
    end
  end
end
