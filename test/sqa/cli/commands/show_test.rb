# frozen_string_literal: true

require 'test_helper'

module SQA
  module CLI
    module Commands
      class ShowTest < Minitest::Test
        Stock = Struct.new(:name)

        def table_data
          { timestamps: %w[d1 d2], prices: [10.0, 11.0], dollar_changes: [nil, 1.0],
            percent_changes: [nil, 10.0], indicator_data: { 'rsi' => [40.0, 50.0] } }
        end

        def test_build_table_rows_returns_display_and_csv_rows
          rows, csv_rows = ShowTableBuilder.build_table_rows(table_data, ['rsi'])

          assert_equal [['d1', 10.0, nil, nil, 40.0], ['d2', 11.0, 1.0, 10.0, 50.0]], csv_rows
          assert_equal 2, rows.size
          assert_equal 'd2', rows.last.first
        end

        def test_build_table_rows_with_no_dates
          empty = table_data.merge(timestamps: [])

          assert_equal [[], []], ShowTableBuilder.build_table_rows(empty, [])
        end

        def test_title_includes_company_name_when_known
          show = Show.new(ticker: 'msft')

          assert_equal 'MSFT - Microsoft', show.send(:title_for, Stock.new('Microsoft'))
          assert_equal 'MSFT', show.send(:title_for, Stock.new(''))
          assert_equal 'MSFT', show.send(:title_for, Object.new)
        end
      end
    end
  end
end
