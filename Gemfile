source "https://rubygems.org"

gemspec

# Standoc cleanup recovers an undeclared mml: prefix with moxml >= 0.6.90.
gem "metanorma", ">= 3.6.29"
# A fresh resolve can fall back to older plugins. They bring in the separate
# lutaml-model gem, which clashes with the copy inside lutaml.
gem "metanorma-plugin-lutaml", ">= 0.7.121"
gem "nokogiri", "~> 1.19", group: :test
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
