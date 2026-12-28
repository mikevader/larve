# frozen_string_literal: true

require "fileutils"
require "optparse"

require_relative "../larve"

module Larve
  # The command line. Outputs go to files or stdout, everything else to stderr.
  class CLI
    COMMANDS = {
      "run" => "anonymize files", "init" => "draft a config for a file",
      "types" => "list what a column can be", "configs" => "list the bundled configs", "version" => "print the version"
    }.freeze
    KEY_VARIABLE = "LARVE_KEY"

    def initialize(argv, stdin: $stdin, stdout: $stdout, stderr: $stderr, env: ENV)
      @argv = argv.dup
      @stdin = stdin
      @stdout = stdout
      @stderr = stderr
      @env = env
    end

    # The exit status: 0 done, 1 refused or failed, 2 called wrongly.
    def call
      command = @argv.shift
      case command
      when "run", "init", "types", "configs", "version" then send(command)
      when "--version", "-v" then version
      when nil, "help", "--help", "-h" then usage
      else
        @stderr.puts "larve: unknown command; see `larve help`"
        return 2
      end
      0
    rescue Stop
      0
    rescue OptionParser::ParseError => e
      @stderr.puts "larve: #{e.message}"
      2
    rescue Error => e
      @stderr.puts "larve: #{e.message}"
      1
    rescue SystemCallError => e
      @stderr.puts "larve: #{e.message}"
      1
    rescue StandardError => e
      # The message of an unforeseen error may quote a value, so only its place is shown.
      place = e.backtrace&.find { |line| line.include?("/larve/") }&.sub(/\A.*\/(?=larve\/)/, "")
      @stderr.puts "larve: internal error (#{e.class} at #{place || "unknown"}); nothing was written"
      1
    end

    private

    # --help was asked for and answered.
    class Stop < StandardError; end
    private_constant :Stop

    def usage
      @stdout.puts "Usage: larve COMMAND [options]", ""
      COMMANDS.each { |name, text| @stdout.puts "  #{name.ljust(9)}#{text}" }
      @stdout.puts "", "`larve run --help` and `larve init --help` list the options."
    end

    def version = @stdout.puts(VERSION)

    def configs
      ConfigSet.bundled.each { |config| @stdout.puts config.name }
    end

    def types
      Types::ALL.each do |name, type|
        @stdout.puts type.options.empty? ? name : "#{name}  (options: #{type.options.join(", ")})"
      end
    end

    def run
      options = { configs: [] }
      paths = run_parser(options).parse(@argv)
      raise Error, "name the files or folders to anonymize, or - for stdin" if paths.empty?

      run = Run.new(configs: options[:configs].map { |path| Config.load(path) }, key: key(options),
                    scale_amounts: options[:scale_amounts], address_scope: options.fetch(:address_scope, "region"))
      paths == [ "-" ] ? run_stream(run, options) : run_files(run, paths, options)
      @stderr.puts run.report.to_s unless options[:quiet]
    end

    def run_parser(options)
      parser = OptionParser.new
      parser.banner = "Usage: larve run [options] -o FOLDER FILE...\n       larve run [options] -f FORMAT - < FILE > OUTPUT"
      parser.on("-o", "--output FOLDER", "Where the anonymized files go, under the same names") { |value| options[:output] = value }
      parser.on("-c", "--config FILE", "A config; repeat it for several kinds of export") { |value| options[:configs] << value }
      parser.on("-f", "--format FORMAT", [ "csv", "json" ], "What stdin holds: csv or json") { |value| options[:format] = value }
      parser.on("--scale-amounts FACTOR", Float, "Multiply every amount, e.g. 0.8") { |value| options[:scale_amounts] = value }
      parser.on("--address-scope SCOPE", Context::ADDRESS_SCOPES, "Move addresses within the language region (default) or the canton") { |value| options[:address_scope] = value }
      parser.on("--key-file FILE", "Same key, same replacements in every run; also read from #{KEY_VARIABLE}.", "Whoever has the key can test guesses against the output") { |value| options[:key_file] = value }
      parser.on("--force", "Overwrite files in the output folder") { options[:force] = true }
      parser.on("-q", "--quiet", "No report") { options[:quiet] = true }
      help(parser)
    end

    def help(parser)
      parser.on("-h", "--help", "This help") do
        @stdout.puts parser
        raise Stop
      end
      parser
    end

    def key(options)
      key = options[:key_file] ? File.binread(options[:key_file]).strip : @env[KEY_VARIABLE]
      return key unless key.nil? || key.empty?

      raise Error, "the key file is empty" if options[:key_file]
    end

    def run_stream(run, options)
      raise Error, "say what stdin holds with --format csv or --format json" unless options[:format]
      raise Error, "stdin goes to stdout; leave out --output" if options[:output]

      run.add("stdin", @stdin.binmode.read, format: Formats::ALL.fetch(options[:format]))
      output = run.call.fetch("stdin")
      @stdout.binmode if @stdout.respond_to?(:binmode)
      @stdout.write(output)
    end

    def run_files(run, paths, options)
      folder = options[:output] or raise Error, "say where the output goes with --output FOLDER"
      raise Error, "- can't be mixed with files" if paths.include?("-")

      files = paths.flat_map { |path| File.directory?(path) ? files_in(path) : [ path ] }
      raise Error, "there are no files to anonymize" if files.empty?

      check_output(folder, files, options[:force])
      files.each { |path| run.add(File.basename(path), File.binread(path)) }
      write(folder, run.call)
    end

    # Files of other kinds in a folder are named, so that nobody takes them for anonymized.
    def files_in(folder)
      files = Dir.children(folder).sort.reject { |name| name.start_with?(".") }.map { |name| File.join(folder, name) }
      known, other = files.partition { |path| File.file?(path) && Formats.for(path) }
      other.each { |path| @stderr.puts "larve: left out #{path}" }
      known
    end

    def check_output(folder, files, force)
      if files.any? { |path| File.exist?(folder) && File.identical?(File.dirname(path), folder) }
        raise Error, "the output folder holds an input file; choose another"
      end

      existing = files.map { |path| File.basename(path) }.select { |name| File.exist?(File.join(folder, name)) }
      raise Error, "#{folder} already holds #{existing.join(", ")}; --force overwrites" if existing.any? && !force
    end

    # All files are written under temporary names first and renamed once every one is complete.
    def write(folder, outputs)
      FileUtils.mkdir_p(folder)
      parts = outputs.map { |name, bytes| [ File.join(folder, ".#{name}.part"), File.join(folder, name), bytes ] }
      parts.each { |part, _, bytes| File.binwrite(part, bytes) }
      parts.each { |part, path, _| File.rename(part, path) }
    ensure
      parts&.each { |part, _, _| FileUtils.rm_f(part) }
    end

    def init
      options = { header_row: 1 }
      parser = OptionParser.new
      parser.banner = "Usage: larve init [options] FILE > CONFIG.yml"
      parser.on("--header-row ROW", Integer, "The row with the column names (default 1)") { |value| options[:header_row] = value }
      parser.on("--sheet NAME", "The sheet of a workbook that has several") { |value| options[:sheet] = value }
      path, *rest = help(parser).parse(@argv)
      raise Error, "name one file to draft a config for" if path.nil? || rest.any?
      raise Error, "the header row is 1 or more" unless options[:header_row].positive?

      format = Formats.for(path) or raise Error, "only #{Formats::ALL.keys.join(", ")} files can be read"
      parts = Formats.read(format, File.binread(path), File.basename(path)).parts
      parts = parts.select { |part| part.label.end_with?("sheet #{options[:sheet].inspect}") } if options[:sheet]
      raise Error, "there is nothing to draft a config from" if parts.empty?
      raise Error, "choose one with --sheet: #{parts.map(&:label).join("; ")}" if parts.size > 1

      name = File.basename(path, ".*").downcase.gsub(/[^\p{L}\d]+/, "-")
      @stdout.puts Draft.call(parts.first, name:, header_row: options[:header_row])
    end
  end
end
