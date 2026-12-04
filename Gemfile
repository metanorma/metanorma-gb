source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec

# Canonical dependency line: relaton 3.x prerelease monogem across the fleet.
# The render engine ships inside the consolidated relaton gem (relaton 3.1.x
# carries lib/relaton/render); the retired standalone relaton-render gem is
# NOT in the bundle - its copy shadows the monogem's (the metanorma-plateau
# Unrenderable shadowing, fixed by iec#641's drop).
gem "relaton", "~> 3.1.8"
gem "pubid", "~> 2.0"
gem "lutaml-model", "~> 0.8"
gem "kaleidl", "~> 0.1" # LADL label-style profile engine (metanorma-document#215 item 5)
gem "leptris", "~> 1.9.384"
gem "moxml", "~> 0.5"

# isodoc runs as a git gem here (SCSS on board), so the CSS pipeline needs the embedded compiler

gem "sassc-embedded", "~> 1.80"

# The TEMPORARY cross-PR pins (standoc#1232, document#45, iso
# model-validation-migration, core#18, mirror svgmap handlers) all merged.
gem "metanorma-standoc", "~> 3.5.42"
gem "metanorma-document", "~> 0.5.15"
gem "isodoc", "~> 3.7.9"

eval_gemfile("Gemfile.devel") rescue nil

gem "metanorma-mirror", github: "metanorma/metanorma-mirror", branch: "main"
# TEMPORARY pin: the logo records schema wave — the cover renderer
# cutover and the iso theme yaml migration (metanorma-iso#1929) live on
# that branch; main and the released 3.5.38 call methods it defines.
# Flip to main once it merges.
gem "metanorma-iso", github: "metanorma/metanorma-iso",
                     branch: "feat/theme-logo-records"
gem "metanorma-core", "~> 0.2.7" # published flavor/taste table (metanorma-core#18)
