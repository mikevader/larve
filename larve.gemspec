# frozen_string_literal: true

require_relative "lib/larve/version"

Gem::Specification.new do |spec|
  spec.name = "larve"
  spec.version = Larve::VERSION
  spec.authors = [ "Michael Mühlebach" ]
  spec.summary = "Anonymizes CSV, Excel and JSON exports so that they still look and join like the original"
  spec.description = "Replaces personal data in exports with invented values that are valid for their kind " \
                     "(Swiss addresses, AHV numbers, GLNs, IBANs, names, dates) and keeps equal values equal across files."
  spec.homepage = "https://github.com/mikevader/larve"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3"

  spec.metadata = {
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/main/CHANGELOG.md",
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "rubygems_mfa_required" => "true"
  }

  spec.files = Dir["lib/**/*.rb", "data/*", "configs/*.yml", "exe/*", "README.md", "LICENSE", "CHANGELOG.md"]
  spec.bindir = "exe"
  spec.executables = [ "larve" ]

  spec.add_dependency "bigdecimal", ">= 3.1"
  spec.add_dependency "csv", "~> 3.3"
  spec.add_dependency "rubyXL", "~> 3.5"
end
