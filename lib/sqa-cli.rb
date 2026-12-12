# frozen_string_literal: true

# This file must be named sqa-cli.rb (not sqa_cli.rb) because it is the
# gem's entry point: spec.name is 'sqa-cli' and Bundler/RubyGems resolve
# `require 'sqa-cli'` to lib/sqa-cli.rb by exact match on the gem name.
# Renaming this file would break that require path for all consumers.
# (Naming/FileName is excluded for this path in .rubocop.yml.common.)

# Load the SQA gem first (the actual financial analysis library)
require 'sqa'

# Then load CLI components
require_relative 'sqa/cli/version'
require_relative 'sqa/cli/app'

module SQA
  module CLI
    # Namespace for the classes that carry out each CLI command (e.g. Show,
    # Backtest, Analyze). Parsing and dispatch live in SQA::CLI::App (Thor).
    module Commands
    end
  end
end
