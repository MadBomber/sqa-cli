# frozen_string_literal: true

module SQA
  module CLI
    # Decides which Gemfile, if any, `bin/sqa-cli` should activate before it
    # loads anything else.
    #
    # Run from a checkout, the launcher has to activate the repo's bundle:
    # without it `require 'sqa'` resolves against whatever the active Ruby's
    # gemset happens to hold, which in dev bundle mode is not the sibling
    # `../sqa` checkout and may be nothing at all.
    #
    # The workspace's direnv exports BUNDLE_GEMFILE as a bare relative name
    # ("Gemfile" or "Gemfile.local"), which Bundler would resolve against the
    # current directory. It is resolved against the checkout here instead, so
    # the launcher works from any directory.
    #
    # An installed gem ships no Gemfile; there RubyGems has already activated
    # the gem's declared dependencies and there is nothing to do.
    #
    # This file must stay free of dependencies: it runs before the bundle is
    # active.
    module LaunchBundle
      module_function

      # @param repo_root [String] directory holding bin/ and lib/
      # @param env_value [String, nil] raw BUNDLE_GEMFILE from the environment
      # @return [String, nil] absolute Gemfile path, or nil when repo_root is
      #   an installed gem rather than a checkout
      def gemfile_path(repo_root, env_value)
        default = File.join(repo_root, 'Gemfile')
        return nil unless File.exist?(default)

        name = env_value.to_s.strip
        return default if name.empty?

        path = File.absolute_path?(name) ? name : File.join(repo_root, name)
        File.exist?(path) ? path : default
      end

      # Activates the checkout's bundle, if there is one.
      #
      # @param repo_root [String]
      # @param env [Hash] environment to read and update (ENV by default)
      # @return [String, nil] the Gemfile activated, or nil if none was
      def activate!(repo_root, env: ENV)
        gemfile = gemfile_path(repo_root, env['BUNDLE_GEMFILE'])
        return nil unless gemfile

        env['BUNDLE_GEMFILE'] = gemfile
        require 'bundler/setup'
        gemfile
      end
    end
  end
end
