# Architecture

Overview of the SQA CLI application architecture and design decisions.

## Project Structure

```
sqa-cli/
├── bin/
│   └── sqa                  # Executable entry point
├── lib/
│   └── sqa/cli/
│       ├── commands/        # Command implementations
│       │   ├── base.rb      # Base command class
│       │   ├── analyze.rb
│       │   ├── backtest.rb
│       │   ├── genetic.rb
│       │   ├── pattern.rb
│       │   ├── kbs.rb
│       │   ├── stream.rb
│       │   └── optimize.rb
│       ├── app.rb           # Thor application (options, help, dispatch)
│       └── version.rb       # Version info
├── test/                    # Minitest suite
├── data/
│   ├── stocks/              # Stock price CSV files
│   └── portfolios/          # Portfolio data
├── docs/                    # MkDocs documentation
├── Gemfile                  # Ruby dependencies
├── Rakefile                 # Rake tasks
└── mkdocs.yml              # Documentation config
```

## Design Patterns

### Command Pattern

SQA CLI uses the **Command Pattern** on top of [Thor](https://github.com/rails/thor):
the Thor app declares each command and its options, and hands the parsed
options to a command class that does the work.

```ruby
class App < Thor
  desc 'analyze', 'Run various analysis methods (FPOP, regime, seasonal)'
  opt Commands::Analyze, :methods, aliases: '-m', type: :array
  def analyze = run_command(Commands::Analyze)
end
```

**Benefits:**
- Easy to add new commands
- Each command is independent
- Clear separation of concerns
- Similar to git, docker, kubectl

### Inheritance Hierarchy

```
Commands::Base
  ├── Commands::Analyze
  ├── Commands::Backtest
  ├── Commands::Genetic
  ├── Commands::Pattern
  ├── Commands::Kbs
  ├── Commands::Stream
  └── Commands::Optimize
```

All commands inherit from `Commands::Base` which provides:
- Option defaults and type coercion (parsing is Thor's job)
- Stock data loading
- Common output formatting
- Error handling
- Debug support

### Module Namespacing

```ruby
module SQA
  module CLI
    module Commands
      class Analyze < Base
        # ...
      end
    end
  end
end
```

**Benefits:**
- Avoids naming conflicts
- Clear organization
- Easy to understand relationships

## Core Components

### 1. App (`lib/sqa/cli/app.rb`)

A `Thor` subclass.

**Responsibilities:**
- Declare each command, its options, types, enums and help text
- Parse the command line and dispatch
- Report unknown commands, bad option values and command failures on stderr with a non-zero exit

**Key Methods:**
- `start(argv)` - Entry point; rewrites `COMMAND --help` to `help COMMAND`
- `opt(command_class, name, **spec)` - A `method_option` whose default comes from the command class
- `run_command(command_class)` - Loads `sqa` if the command needs it, builds the command and runs it

### 2. Base Command (`lib/sqa/cli/commands/base.rb`)

**Responsibilities:**
- Merge defaults into the parsed options and coerce their types
- Stock data loading
- Common formatting

**Key Methods:**
- `Base.normalize(options)` - Defaults + given options, coerced
- `initialize(options = {})` - Setup
- `execute` - Abstract (must override)
- `load_stock` - Load stock data
- `print_header`, `print_section` - Format output

### 3. Individual Commands

Each command class declares:
- `DEFAULTS` - Option defaults (also read by the Thor app)
- `OPTION_TYPES` - Coercions for values Thor cannot fully shape (`:float`, `:integer`, `:list`, ...)
- `DESCRIPTION` - Long help text
- `execute` - Main execution logic

### 4. Version Module (`lib/sqa/cli/version.rb`)

Simple module defining the version constant:

```ruby
module SQA
  module CLI
    VERSION = "0.1.0"
  end
end
```

## Data Flow

```mermaid
graph LR
    A[User] --> B[bin/sqa]
    B --> C[App - Thor]
    C --> D{Command?}
    D -->|analyze| E[Commands::Analyze]
    D -->|backtest| F[Commands::Backtest]
    D -->|pattern| G[Commands::Pattern]
    E --> H[SQA Gem]
    F --> H
    G --> H
    H --> I[Data Files]
    E --> J[Output]
    F --> J
    G --> J
```

## Option Parsing

Options are declared with Thor, next to the command they belong to:

```ruby
# Options every command accepts
class_option :ticker, aliases: '-t', type: :string, default: 'AAPL', banner: 'SYMBOL'

# Command-specific options
opt Commands::Show, :timeframe, aliases: '-f', type: :numeric, banner: 'DAYS'
```

List options accept commas or spaces: `--indicators sma,rsi` or `--indicators sma rsi`.

**Features:**
- Short and long options (-t, --ticker)
- Type conversion
- Default values
- Help generation
- Error handling

## Error Handling

Errors are caught and displayed to the user:

```ruby
def load_stock
  # ...
rescue => e
  puts "Error loading stock data: #{e.message}"
  exit 1
end
```

Exit codes:
- `0` - Success
- `1` - Error
- `2` - Unknown command

## Testing Strategy

Uses **Minitest** with the following approach:

### Test Organization

```
test/
├── test_helper.rb           # Test configuration
└── sqa/cli/
    ├── version_test.rb      # Version tests
    ├── app_test.rb          # Thor app tests
    └── commands/            # Command class tests
```

### Test Coverage

Current coverage:
- Version info
- Thor app: options, dispatch, error exits
- Help display
- Unknown commands
- Version command

**To Run:**
```bash
bundle exec rake test
```

## Dependencies

### Runtime Dependencies

- `sqa` - Core analysis library (local path)
- `debug_me` - Debugging utility (from GitHub)

### Development Dependencies

- `minitest` - Testing framework
- `minitest-reporters` - Colored test output
- `rake` - Build tool
- `rubocop` - Code linting
- `rubocop-minitest` - Minitest-specific linting

## Design Decisions

### 1. Why Command Pattern?

**Alternatives considered:**
- Single monolithic script
- Function-based approach

**Chosen because:**
- Scalability - Easy to add commands
- Maintainability - Each command isolated
- Testability - Test commands independently
- Industry standard - Similar to popular CLIs

### 2. Why Minitest vs RSpec?

**User preference:**
- Simpler syntax
- Faster execution
- Standard library (Ruby 1.9+)
- Less DSL magic

### 3. Why DebugMe gem?

**User requirement:**
- Better than `puts` debugging
- Structured debug output
- Easy to enable/disable
- Context preservation

### 4. Why Local SQA Gem?

**Development workflow:**
- Active development
- Easy to modify both projects
- No gem publishing needed
- Clear dependency relationship

## Extension Points

To add a new command:

1. **Create command file:**
   ```ruby
   # lib/sqa/cli/commands/new_command.rb
   class Commands::NewCommand < Base
     def execute
       # Implementation
     end
   end
   ```

2. **Declare it in the Thor app:**
   ```ruby
   # lib/sqa/cli/app.rb
   desc 'new_command', 'Summary'
   def new_command = run_command(Commands::NewCommand)
   ```

3. **Add tests:**
   ```ruby
   # test/sqa/cli/new_command_test.rb
   class NewCommandTest < Minitest::Test
     # Tests
   end
   ```

4. **Update documentation:**
   - Add to CLI Reference
   - Add usage examples
   - Update navigation

## Performance Considerations

### Current State

- Small codebase, minimal overhead
- Most time spent in SQA gem operations
- File I/O for stock data loading

### Future Optimizations

- **Caching:** Cache loaded stock data
- **Lazy Loading:** Only load needed data
- **Parallel Processing:** For portfolio optimization
- **Progress Indicators:** For long operations

## Security Considerations

### Input Validation

- Ticker symbols validated by SQA gem
- File paths checked before reading
- Options validated by Thor

### Data Safety

- Sample data only (no real trading)
- No external API calls in CLI
- No credential storage

## Future Architecture

Planned enhancements:

1. **Configuration File:**
   - YAML/TOML config
   - User preferences
   - Default options

2. **Plugin System:**
   - Custom commands
   - Strategy plugins
   - Indicator plugins

3. **Output Formats:**
   - JSON output
   - CSV export
   - HTML reports

4. **Interactive Mode:**
   - REPL for exploration
   - Persistent sessions
   - Command history

## See Also

- [CLI Reference](cli-reference.md) - Complete command reference
- [Testing](testing.md) - Testing guide
- [Contributing](contributing.md) - Development guide
