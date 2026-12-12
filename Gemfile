source "https://rubygems.org"

gemspec

# metanorma-iso 3.5.57 on rubygems predates the metanorma ~> 3.0.1
# migration (metanorma/metanorma-iso#2046); pin the migrated branch
# until the post-migration release publishes.
gem "metanorma-iso", github: "metanorma/metanorma-iso",
                     branch: "chore/metanorma-3-0-floor"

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
