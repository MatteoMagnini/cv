# frozen_string_literal: true

require 'bibtex'

def normalize_doi(value)
  value.to_s.strip.downcase.sub(%r{\A(?:https?://(?:dx\.)?doi\.org/|doi:\s*)}, '')
end

def normalize_title(value)
  value.to_s
       .unicode_normalize(:nfkd)
       .downcase
       .gsub(/[^\p{Alnum}]/, '')
end

def same_publication?(left, right)
  left_doi = normalize_doi(left[:doi])
  left_title = normalize_title(left[:title])
  (!left_doi.empty? && left_doi == normalize_doi(right[:doi])) ||
    (!left_title.empty? && left_title == normalize_title(right[:title]))
end

def clean_bibliography(bibliography)
  seen = []
  bibliography.entries.values.each do |entry|
    if seen.any? { |existing| same_publication?(existing, entry) }
      bibliography.delete(entry)
    else
      entry.delete(:url) unless normalize_doi(entry[:doi]).empty?
      seen << entry
    end
  end
end

if $PROGRAM_NAME == __FILE__
  bibliography = BibTeX.open('bibliography.bib')
  clean_bibliography(bibliography)
  File.write('bibliography.bib', bibliography.to_s)
end
