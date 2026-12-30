source "https://rubygems.org"

gemspec

# TEMPORARY: metanorma 3.6.25 and 3.6.26 leave the component stylesheets
# out of rendered HTML. The fix (metanorma/metanorma#2118) is on main but
# not on rubygems; drop this pin once a later version publishes.
gem "metanorma", github: "metanorma/metanorma", branch: "main"
# TEMPORARY: the strict validator new in moxml 0.6.90 makes metanorma
# reject MathML stems with an undeclared mml: prefix on the root, which it
# supports. Drop this cap once metanorma parses them again.
gem "moxml", "< 0.6.90"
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
