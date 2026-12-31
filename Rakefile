require "bundler/gem_tasks"
require "rspec/core/rake_task"
require "metanorma/gem_tasks"

module Metanorma
  module GemTasks
    module_function

    def fonts_placeholder
      <<~TEXT
        $bodyfont: '{{bodyfont}}';
        $headerfont: '{{headerfont}}';
        $monospacefont: '{{monospacefont}}';
        $titlefont: '{{titlefont}}';
      TEXT
    end
  end
end

Metanorma::GemTasks.install
RSpec::Core::RakeTask.new(:spec)

task :default => :spec
