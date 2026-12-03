#!/usr/bin/env ruby
# frozen_string_literal: true

require 'bibtex'
require_relative 'bibtex_prettifier'

def include_missing_papers(bibliography)
  Dir.glob('bibtex/*.bib').each do |path|
    local = BibTeX.open(path)
    abort "Invalid BibTeX in #{path}" unless local.errors.empty?

    local.entries.each_value do |entry|
      existing = bibliography.entries.values.find { |current| same_publication?(current, entry) }
      if existing
        entry.fields.each { |field, value| existing[field] ||= value.dup }
      else
        bibliography.add(entry.dup)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  bibliography = File.exist?('bibliography.bib') ? BibTeX.open('bibliography.bib') : BibTeX::Bibliography.new
  include_missing_papers(bibliography)
  File.write('bibliography.bib', bibliography.to_s)
end
