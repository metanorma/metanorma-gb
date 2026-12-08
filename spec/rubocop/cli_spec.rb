require "json"
require "open3"
require "rubocop"
require "tmpdir"

RSpec.describe RuboCop::CLI do
  let(:root) { File.expand_path("../..", __dir__) }

  def lint_with_empty_cache(cache)
    proxy = "http://127.0.0.1:1"
    env = { "RUBOCOP_CACHE_ROOT" => cache, "http_proxy" => proxy,
            "https_proxy" => proxy, "no_proxy" => "" }
    args = %w[bundle exec rubocop --cache false --format json --stdin smoke.rb]
    output, errors, status = Open3.capture3(
      env, *args, stdin_data: "# RuboCop smoke test\n", chdir: root
    )
    unless [0, 1].include?(status.exitstatus)
      raise "RuboCop failed to start: #{errors}"
    end

    JSON.parse(output)
  end

  def tracked_paths(*patterns)
    paths, status = Open3.capture2(
      "git", "ls-files", "-z", "--", *patterns, chdir: root
    )
    raise "git ls-files failed" unless status.success?

    paths.split("\0")
  end

  it "inspects a Ruby file with an empty cache and no network access" do
    Dir.mktmpdir("gb-rubocop") do |cache|
      report = lint_with_empty_cache(cache)
      expect(report.dig("summary", "inspected_file_count")).to eq(1)
    end
  end

  it "keeps the lockfile out of version control" do
    expect(tracked_paths("Gemfile.lock")).to be_empty
  end

  it "ignores a locally generated lockfile" do
    _, status = Open3.capture2(
      "git", "check-ignore", "--no-index", "Gemfile.lock", chdir: root
    )
    expect(status).to be_success
  end

  it "keeps generated render outputs out of version control" do
    patterns = %w[.asciidoc.log.txt test.* test_compliant.html test_htmlimages/]
    expect(tracked_paths(*patterns)).to be_empty
  end
end
