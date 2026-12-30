# frozen_string_literal: true

require 'test_helper'

module SQA
  module CLI
    class AppTest < Minitest::Test
      # A stand-in command class that records what it was built with.
      class Recorder < Commands::Base
        DEFAULTS     = {}.freeze
        OPTION_TYPES = {}.freeze

        class << self
          attr_accessor :seen, :failure

          def uses_sqa? = false
        end

        def execute
          raise self.class.failure if self.class.failure

          self.class.seen = options
        end
      end

      def setup
        Recorder.seen    = nil
        Recorder.failure = nil
      end

      # Runs the app, returning [stdout, stderr, exit status or nil].
      def run_app(*argv)
        status = nil
        out, err = capture_io do
          App.start(argv)
        rescue SystemExit => e
          status = e.status
        end
        [out, err, status]
      end

      # Runs one command with its real command class swapped for the recorder,
      # returning the options the command class would have received.
      def options_for(command_class, *argv)
        seen = nil
        builder = lambda do |options|
          seen = command_class.normalize(options)
          Recorder.new(options)
        end
        command_class.stub(:new, builder) do
          command_class.stub(:uses_sqa?, false) { run_app(*argv) }
        end
        seen
      end

      def test_no_arguments_lists_the_commands
        out, = run_app

        assert_match(/Simple Qualitative Analysis/, out)
        assert_match(/sqa backtest\s+# Run strategy backtests/, out)
        assert_match(/sqa help COMMAND/, out)
      end

      def test_help_command_and_help_flag
        assert_match(/Commands:/, run_app('help').first)
        assert_match(/Commands:/, run_app('--help').first)
      end

      def test_version_command_and_flags
        %w[version --version -v].each do |arg|
          assert_equal "sqa version #{VERSION}\n", run_app(arg).first
        end
      end

      def test_unknown_command_fails
        _, err, status = run_app('unknown')

        assert_match(/Could not find command "unknown"/, err)
        assert_equal 1, status
      end

      def test_every_command_is_registered_with_a_summary_and_description
        commands = App.commands.except('help', 'tree', 'version')

        expected = %w[analyze backtest chart dashboard finviz genetic indicators kbs movers optimize pattern
                      refresh screen show stream]
        assert_equal expected, commands.keys.sort
        commands.each_value do |command|
          refute_empty command.description
          refute_empty command.long_description.to_s.strip, "#{command.name} has no long description"
        end
      end

      def test_command_help_shows_usage_options_and_description
        out, = run_app('help', 'show')

        assert_match(/sqa show/, out)
        assert_match(/-f, \[--timeframe=DAYS\]/, out)
        assert_match(/Default: 30/, out)
        assert_match(/supports any TA-Lib technical indicator/, out)
      end

      def test_normalize_argv_turns_a_command_help_flag_into_help_command
        assert_equal %w[help show], App.normalize_argv(%w[show --help])
        assert_equal %w[help backtest], App.normalize_argv(%w[backtest -s RSI -h])
        assert_equal %w[--help], App.normalize_argv(%w[--help])
        assert_equal %w[show -t MSFT], App.normalize_argv(%w[show -t MSFT])
        assert_empty App.normalize_argv([])
      end

      def test_command_help_flag_matches_help_command
        assert_equal run_app('help', 'backtest').first, run_app('backtest', '--help').first
      end

      def test_defaults_reach_the_command
        options = options_for(Commands::Show, 'show')

        assert_equal 'AAPL', options[:ticker]
        assert_equal 30, options[:timeframe]
        assert_empty options[:indicators]
        refute options[:verbose]
      end

      def test_short_and_long_options_reach_the_command
        options = options_for(Commands::Show, 'show', '-t', 'msft', '-f', '5', '--csv', 'out.csv', '-v')

        assert_equal 'MSFT', options[:ticker]
        assert_equal 5, options[:timeframe]
        assert_equal 'out.csv', options[:csv]
        assert options[:verbose]
      end

      def test_lists_accept_commas_or_spaces
        assert_equal %w[sma rsi], options_for(Commands::Show, 'show', '-i', 'SMA,rsi')[:indicators]
        assert_equal %w[sma rsi], options_for(Commands::Show, 'show', '-i', 'SMA', 'rsi')[:indicators]
        assert_equal %w[AAPL MSFT], options_for(Commands::Optimize, 'optimize', '--tickers', 'aapl,msft')[:tickers]
        assert_equal %w[RSI MACD], options_for(Commands::Stream, 'stream', '-s', 'RSI,MACD')[:strategies]
      end

      def test_refresh_takes_tickers_as_arguments
        assert_empty options_for(Commands::Refresh, 'refresh')[:tickers]
        assert_equal %w[nvda amd], options_for(Commands::Refresh, 'refresh', 'NVDA', 'amd')[:tickers]
        assert_equal %w[nvda amd], options_for(Commands::Refresh, 'refresh', 'NVDA,AMD')[:tickers]
        assert options_for(Commands::Refresh, 'refresh', '--rotate')[:rotate]
        refute options_for(Commands::Refresh, 'refresh')[:rotate]
        assert_equal %w[fmp yahoo_finance],
                     options_for(Commands::Refresh, 'refresh', 'nvda', '-s', 'fmp,yahoo_finance')[:sources]
      end

      def test_refresh_sources_leave_the_tickers_after_them_alone
        options = options_for(Commands::Refresh, 'refresh', '--rotate', '--sources', 'alpha_vantage', 'rnmby')

        assert_equal %w[alpha_vantage], options[:sources]
        assert_equal %w[rnmby], options[:tickers]
      end

      def test_a_mistyped_option_is_refused_not_taken_as_a_ticker
        Commands::Refresh.stub(:new, ->(*) { flunk 'refresh ran' }) do
          _, err, status = run_app('refresh', '--retate')

          assert_match(/Unknown switches "--retate"/, err)
          assert_equal 1, status
        end
      end

      def test_numeric_options_keep_their_declared_type
        options = options_for(Commands::Backtest, 'backtest', '-c', '5000', '--commission', '2')

        assert_instance_of Float, options[:capital]
        assert_in_delta 5000.0, options[:capital]
        assert_in_delta 2.0, options[:commission]
      end

      def test_boolean_and_renamed_options
        assert options_for(Commands::Finviz, 'finviz', '--losers', '-n', '3')[:losers]
        assert_equal 3, options_for(Commands::Finviz, 'finviz', '-n', '3')[:limit]
        assert_equal 7, options_for(Commands::Pattern, 'pattern', '-w', '7')[:window]
        assert options_for(Commands::Kbs, 'kbs', '--show-rules')[:show_rules]
        assert_equal 'variance', options_for(Commands::Optimize, 'optimize', '-m', 'variance')[:method]
        assert_equal '3m', options_for(Commands::Movers, 'movers', '-p', '3m')[:period]
        assert_in_delta 1.5, options_for(Commands::Movers, 'movers', '--min-volume', '1.5')[:min_volume]
      end

      def test_screen_takes_its_condition_as_an_argument
        options = options_for(Commands::Screen, 'screen', 'rsi_14 < 30', '-o', 'rsi_14', '-n', '5', '-c', 'atr_14 volume',
                              '--tickers', 'KO,IBM', '-N', 'oversold', '--stale')

        assert_equal 'rsi_14 < 30', options[:condition]
        assert_equal 'rsi_14', options[:order]
        assert_equal 5, options[:limit]
        assert_equal ['atr_14 volume'], options[:columns]
        assert_equal %w[ko ibm], options[:tickers]
        assert_equal 'oversold', options[:named]
        assert options[:stale]
      end

      def test_screen_all_is_a_flag
        assert options_for(Commands::Screen, 'screen', '--all')[:all]
        assert options_for(Commands::Screen, 'screen', '-A', '-n', '5')[:all]
        refute options_for(Commands::Screen, 'screen', 'close > 5')[:all]
      end

      def test_screen_needs_no_condition
        options = options_for(Commands::Screen, 'screen', '--list')

        assert_nil options[:condition]
        assert options[:list]
      end

      def test_an_invalid_enum_value_fails_before_the_command_runs
        _, err, status = run_app('backtest', '--strategy', 'NOPE')

        assert_match(/Expected '--strategy' to be one of RSI/, err)
        assert_equal 1, status
      end

      def test_a_failing_command_reports_the_error_and_exits_non_zero
        Recorder.failure = 'boom'
        _, err, status = Commands::Indicators.stub(:new, ->(options) { Recorder.new(options) }) do
          Commands::Indicators.stub(:uses_sqa?, false) { run_app('indicators') }
        end

        assert_match(/Error executing command: boom/, err)
        assert_equal 1, status
      end
    end
  end
end
