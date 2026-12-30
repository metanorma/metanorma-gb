source "https://rubygems.org"

gemspec

gem "nokogiri", group: :test
gem "rake"
gem "rspec"
gem "rubocop"
gem "simplecov"
gem "timecop"
gem "guard"
gem "guard-rspec"
gem "canon"
gem "kaleidl", ">= 0.1.11"
gem "sassc-embedded", "~> 1"

group :development do
  gem "rubocop-performance"
  gem "rubocop-rake"
  gem "rubocop-rspec"
end

eval_gemfile("Gemfile.devel") rescue nil
