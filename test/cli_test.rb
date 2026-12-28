# frozen_string_literal: true

require_relative "test_helper"

class CliTest < Minitest::Test
  CUSTOMERS = "Vorname,Nachname\nEva,Roth\nBeat,Muster\n"

  def setup
    @folder = Dir.mktmpdir
    write("customers.csv", CUSTOMERS)
    write("config.yml", "columns:\n  Vorname: first_name\n  Nachname: last_name\n")
  end

  def teardown = FileUtils.remove_entry(@folder)

  def path(name) = File.join(@folder, name)
  def write(name, text) = File.write(path(name), text)

  def larve(*args, input: "", env: {})
    @out = StringIO.new
    @err = StringIO.new
    Larve::CLI.new(args, stdin: StringIO.new(input), stdout: @out, stderr: @err, env:).call
  end

  def test_files_go_to_the_output_folder_and_the_input_stays
    assert_equal 0, larve("run", "-c", path("config.yml"), "-o", path("out"), path("customers.csv")), -> { @err.string }

    refute_match(/\bRoth\b/, File.read(path("out/customers.csv")))
    assert_equal CUSTOMERS, File.read(path("customers.csv"))
    assert_empty @out.string
    assert_includes @err.string, "2 records"
  end

  def test_stdin_to_stdout
    assert_equal 0, larve("run", "-q", "-c", path("config.yml"), "-f", "csv", "-", input: CUSTOMERS)

    assert_equal 3, @out.string.lines.size
    refute_match(/\bRoth\b/, @out.string)
    assert_empty @err.string
  end

  def test_one_bad_file_leaves_no_output_at_all
    write("other.csv", "Vorname,Nachname,Hobby\nEva,Roth,Jassen\n")

    assert_equal 1, larve("run", "-c", path("config.yml"), "-o", path("out"), path("customers.csv"), path("other.csv"))
    refute_path_exists path("out")
  end

  def test_a_folder_is_read_and_what_is_left_out_is_named
    Dir.mkdir(path("in"))
    write("in/customers.csv", CUSTOMERS)
    write("in/letter.pdf", "x")

    assert_equal 0, larve("run", "-c", path("config.yml"), "-o", path("out"), path("in"))
    assert_equal [ "customers.csv" ], Dir.children(path("out"))
    assert_includes @err.string, "letter.pdf"
  end

  def test_inputs_and_existing_outputs_are_not_overwritten
    assert_equal 1, larve("run", "-c", path("config.yml"), "-o", @folder, "--force", path("customers.csv"))

    Dir.mkdir(path("out"))
    write("out/customers.csv", "old")
    assert_equal 1, larve("run", "-c", path("config.yml"), "-o", path("out"), path("customers.csv"))
    assert_equal "old", File.read(path("out/customers.csv"))
    assert_equal 0, larve("run", "-c", path("config.yml"), "-o", path("out"), "--force", path("customers.csv"))
  end

  def test_the_same_key_gives_the_same_output
    arguments = [ "run", "-q", "-c", path("config.yml"), "-f", "csv", "-" ]
    outputs = Array.new(2) { larve(*arguments, input: CUSTOMERS, env: { "LARVE_KEY" => RunHelper::KEY }) && @out.string }

    assert_equal(*outputs)
    write("key", "#{RunHelper::KEY}\n")
    larve(*arguments[0..1], "--key-file", path("key"), *arguments[2..], input: CUSTOMERS)
    assert_equal outputs.first, @out.string
  end

  def test_init_drafts_a_config_that_runs
    assert_equal 0, larve("init", path("customers.csv"))
    write("draft.yml", @out.string)

    assert_equal 0, larve("run", "-c", path("draft.yml"), "-o", path("out"), path("customers.csv")), -> { @err.string }
  end

  def test_an_unforeseen_error_does_not_show_its_message
    broken = Object.new
    def broken.binmode = raise("Eva Roth")
    @err = StringIO.new
    status = Larve::CLI.new([ "run", "-c", path("config.yml"), "-f", "csv", "-" ], stdin: broken, stdout: StringIO.new, stderr: @err, env: {}).call

    assert_equal 1, status
    refute_includes @err.string, "Roth"
  end

  def test_wrong_calls
    assert_equal 2, larve("dance")
    assert_equal 2, larve("run", "--nope")
    assert_equal 1, larve("run")
    assert_equal 0, larve("run", "--help")
    assert_equal 0, larve("types")
    assert_equal 0, larve("configs")
  end
end
